// MessagingViewModel.swift
// TalentSource
// Messaging System — Producer ↔ Talent Conversations (Firestore-backed)

import SwiftUI
import Combine
import UserNotifications
import FirebaseFirestore

// MARK: - Report Reason

enum ReportReason: String, CaseIterable {
    case spam             = "spam"
    case harassment       = "harassment"
    case inappropriateContent = "inappropriate_content"
    case scam             = "scam"
    case other            = "other"

    var displayName: String {
        switch self {
        case .spam:                   return lz("report_spam")
        case .harassment:             return lz("report_harassment")
        case .inappropriateContent:   return lz("report_inappropriate")
        case .scam:                   return lz("report_scam")
        case .other:                  return lz("report_other")
        }
    }
}

// MARK: - Message Model

enum MessageMediaType: String, Codable, Equatable {
    case none
    case image
    case video
}

struct Message: Identifiable, Equatable, Codable {
    let id: String
    let senderId: String
    let senderName: String
    let senderType: String   // "talent" / "producer"
    let content: String
    let createdAt: Date
    var mediaURL: String?
    var mediaType: MessageMediaType

    var senderUserType: UserType? {
        UserType(rawValue: senderType)
    }

    /// Backward-compat alias
    var timestamp: Date { createdAt }

    init(
        id: String = UUID().uuidString,
        senderId: String,
        senderName: String,
        senderType: String,
        content: String,
        createdAt: Date = Date(),
        mediaURL: String? = nil,
        mediaType: MessageMediaType = .none
    ) {
        self.id          = id
        self.senderId    = senderId
        self.senderName  = senderName
        self.senderType  = senderType
        self.content     = content
        self.createdAt   = createdAt
        self.mediaURL    = mediaURL
        self.mediaType   = mediaType
    }
}

// MARK: - Conversation Model

struct Conversation: Identifiable {
    let id: String                       // deterministic: sorted UIDs joined by "_"
    let participantIds: [String]
    let talentId: String
    let talentName: String
    let talentAvatarInitials: String
    let talentFameTier: FameTier
    let talentPhotoURL: String?
    let producerId: String
    let producerName: String
    let producerPhotoURL: String?
    var lastMessageText: String
    var lastMessageSenderId: String
    var lastMessageAt: Date
    var createdAt: Date
    var deletedBy: [String]
    var lastReadAtTalent: Date?
    var lastReadAtProducer: Date?
    var unreadCountForTalent: Int
    var unreadCountForProducer: Int

    /// Returns the OTHER participant's display name (the person you're chatting with)
    func otherName(currentUID: String?) -> String {
        currentUID == talentId ? producerName : talentName
    }
    func otherInitials(currentUID: String?) -> String {
        currentUID == talentId ? String(producerName.prefix(2)) : talentAvatarInitials
    }
    func otherPhotoURL(currentUID: String?) -> String? {
        currentUID == talentId ? producerPhotoURL : talentPhotoURL
    }

    var displayName: String { talentName }
    var initials: String { talentAvatarInitials }

    init(
        id: String,
        participantIds: [String],
        talentId: String,
        talentName: String,
        talentAvatarInitials: String,
        talentFameTier: FameTier,
        talentPhotoURL: String?,
        producerId: String,
        producerName: String,
        producerPhotoURL: String? = nil,
        lastMessageText: String = "",
        lastMessageSenderId: String = "",
        lastMessageAt: Date = Date(),
        createdAt: Date = Date(),
        deletedBy: [String] = [],
        lastReadAtTalent: Date? = nil,
        lastReadAtProducer: Date? = nil,
        unreadCountForTalent: Int = 0,
        unreadCountForProducer: Int = 0
    ) {
        self.id                    = id
        self.participantIds        = participantIds
        self.talentId              = talentId
        self.talentName            = talentName
        self.talentAvatarInitials  = talentAvatarInitials
        self.talentFameTier        = talentFameTier
        self.talentPhotoURL        = talentPhotoURL
        self.producerId            = producerId
        self.producerName          = producerName
        self.producerPhotoURL      = producerPhotoURL
        self.lastMessageText       = lastMessageText
        self.lastMessageSenderId   = lastMessageSenderId
        self.lastMessageAt         = lastMessageAt
        self.createdAt             = createdAt
        self.deletedBy             = deletedBy
        self.lastReadAtTalent      = lastReadAtTalent
        self.lastReadAtProducer    = lastReadAtProducer
        self.unreadCountForTalent  = unreadCountForTalent
        self.unreadCountForProducer = unreadCountForProducer
    }
}

// MARK: - MessagingViewModel

@MainActor
final class MessagingViewModel: ObservableObject {

    static let shared = MessagingViewModel()

    @Published var conversations: [Conversation] = []
    @Published var currentMessages: [Message] = []
    @Published var messageText: String = ""
    @Published var isLoading: Bool = false
    @Published var searchText: String = ""
    @Published var blockedUserIDs: Set<String> = []
    @Published var reportedConversationIDs: Set<String> = []

    private var conversationListener: ListenerRegistration?
    private var messageListener: ListenerRegistration?
    private(set) var currentConversationId: String?

    // Read state is now stored on the conversation doc (lastReadAtTalent / lastReadAtProducer)

    // MARK: - Computed

    var filteredConversations: [Conversation] {
        let source = searchText.isEmpty
            ? conversations
            : conversations.filter {
                $0.talentName.localizedCaseInsensitiveContains(searchText) ||
                $0.producerName.localizedCaseInsensitiveContains(searchText)
            }
        return source.sorted { $0.lastMessageAt > $1.lastMessageAt }
    }

    var totalUnread: Int {
        conversations.reduce(0) { $0 + unreadCount(for: $1) }
    }

    // MARK: - Public API

    func unreadCount(for conversation: Conversation) -> Int {
        guard let uid = FirebaseService.shared.currentUserID else { return 0 }
        if uid == conversation.talentId {
            return max(0, conversation.unreadCountForTalent)
        } else {
            return max(0, conversation.unreadCountForProducer)
        }
    }

    // MARK: - Conversation Listener

    func startConversationListener() {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        conversationListener?.remove()

        let db = Firestore.firestore()
        conversationListener = db.collection("conversations")
            .whereField("participantIds", arrayContains: uid)
            .order(by: "lastMessageAt", descending: true)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else {
                    if let error { print("⚠️ [Messaging] Conversation listener error: \(error.localizedDescription)") }
                    return
                }

                Task { @MainActor in
                    var convos: [Conversation] = []

                    for doc in docs {
                        let data = doc.data()

                        // Skip if soft-deleted by current user
                        let deletedBy = data["deletedBy"] as? [String] ?? []
                        if deletedBy.contains(uid) { continue }

                        if let convo = Self.parseConversation(id: doc.documentID, data: data, currentUID: uid) {
                            convos.append(convo)
                        }
                    }

                    self.conversations = convos
                }
            }
    }

    // MARK: - Message Listener

    func startMessageListener(conversationId: String) {
        stopMessageListener()
        currentConversationId = conversationId
        currentMessages = []

        let db = Firestore.firestore()
        messageListener = db.collection("conversations").document(conversationId)
            .collection("messages")
            .order(by: "createdAt", descending: false)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else {
                    if let error { print("⚠️ [Messaging] Message listener error: \(error.localizedDescription)") }
                    return
                }

                Task { @MainActor in
                    self.currentMessages = docs.compactMap { doc in
                        Self.parseMessage(id: doc.documentID, data: doc.data())
                    }
                }
            }
    }

    func stopMessageListener() {
        messageListener?.remove()
        messageListener = nil
        currentConversationId = nil
        currentMessages = []
    }

    func stopListeners() {
        conversationListener?.remove()
        conversationListener = nil
        stopMessageListener()
        conversations = []
        blockedUserIDs = []
        reportedConversationIDs = []
    }

    // MARK: - Send Message

    func sendMessage(in conversation: Conversation, from senderName: String, senderType: UserType) {
        guard !messageText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        guard let uid = FirebaseService.shared.currentUserID else { return }

        let text = messageText.trimmingCharacters(in: .whitespaces)
        messageText = ""

        let db = Firestore.firestore()
        let msgRef = db.collection("conversations").document(conversation.id)
            .collection("messages").document()

        let now = Date()
        let senderTypeStr = senderType.rawValue

        let msgData: [String: Any] = [
            "senderId": uid,
            "senderName": senderName,
            "senderType": senderTypeStr,
            "content": text,
            "mediaURL": NSNull(),
            "mediaType": "none",
            "createdAt": Timestamp(date: now)
        ]

        // Optimistic local append
        let optimisticMsg = Message(
            id: msgRef.documentID,
            senderId: uid,
            senderName: senderName,
            senderType: senderTypeStr,
            content: text,
            createdAt: now
        )
        if currentConversationId == conversation.id {
            currentMessages.append(optimisticMsg)
        }

        Task {
            do {
                try await msgRef.setData(msgData)

                // Update conversation metadata
                var updateData: [String: Any] = [
                    "lastMessageText": text,
                    "lastMessageSenderId": uid,
                    "lastMessageAt": Timestamp(date: now)
                ]

                // Increment unread counter for the OTHER participant
                let otherUnreadField = uid == conversation.talentId
                    ? "unreadCountForProducer"
                    : "unreadCountForTalent"
                updateData[otherUnreadField] = FieldValue.increment(Int64(1))

                // Remove current user from deletedBy if present, and also the other party
                // so the conversation reappears for both
                if !conversation.deletedBy.isEmpty {
                    updateData["deletedBy"] = [] as [String]
                }

                try await db.collection("conversations").document(conversation.id).updateData(updateData)

                // Wire NEW_MESSAGE notification
                let preview = String(text.prefix(50))
                NotificationService.shared.sendMessageNotification(from: senderName, preview: preview)

                print("✅ [Messaging] Message sent in \(conversation.id)")
            } catch {
                print("⚠️ [Messaging] Send message failed: \(error.localizedDescription)")
            }
        }
    }

    /// Convenience: send a message by conversation ID and text (for quick message sheets)
    func sendMessage(conversationId: String, text: String) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        guard let convo = conversations.first(where: { $0.id == conversationId }) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        let userType = FirebaseService.shared.currentUserType ?? .talent
        let senderName: String
        if userType == .talent {
            senderName = ProfileStore.shared.talentProfile.fullName
        } else {
            let profile = await FirebaseService.shared.fetchProducerProfile()
            senderName = profile?.fullName ?? "Producer"
        }

        // Set messageText so the existing sendMessage method can use it
        await MainActor.run {
            messageText = trimmed
            sendMessage(in: convo, from: senderName, senderType: userType)
        }
    }

    // MARK: - Start Conversation

    /// Creates or returns an existing conversation. Returns the conversation ID.
    func startConversation(
        talentId: String,
        talentName: String,
        talentInitials: String,
        talentFameTier: FameTier,
        talentPhotoURL: String?,
        producerId: String,
        producerName: String,
        producerPhotoURL: String?,
        currentUserType: UserType
    ) async -> String {
        let ids = [talentId, producerId].sorted()
        let convoId = ids.joined(separator: "_")

        // Check if already in local list
        if conversations.contains(where: { $0.id == convoId }) {
            return convoId
        }

        let db = Firestore.firestore()
        let docRef = db.collection("conversations").document(convoId)

        do {
            let doc = try await docRef.getDocument()
            if doc.exists {
                return convoId
            }

            // Create new conversation
            let now = Timestamp(date: Date())
            let talentInit = String(talentInitials.prefix(2))

            let data: [String: Any] = [
                "participantIds": ids,
                "talentId": talentId,
                "talentName": talentName,
                "talentAvatarInitials": talentInit,
                "talentFameTier": talentFameTier.rawValue,
                "talentPhotoURL": talentPhotoURL ?? NSNull(),
                "producerId": producerId,
                "producerName": producerName,
                "producerPhotoURL": producerPhotoURL ?? NSNull(),
                "lastMessageText": "",
                "lastMessageSenderId": "",
                "lastMessageAt": now,
                "createdAt": now,
                "deletedBy": [] as [String]
            ]

            try await docRef.setData(data)
            print("✅ [Messaging] Created conversation \(convoId)")

            // Add locally for immediate UI
            let newConvo = Conversation(
                id: convoId,
                participantIds: ids,
                talentId: talentId,
                talentName: talentName,
                talentAvatarInitials: talentInit,
                talentFameTier: talentFameTier,
                talentPhotoURL: talentPhotoURL,
                producerId: producerId,
                producerName: producerName,
                producerPhotoURL: producerPhotoURL,
                createdAt: Date()
            )
            conversations.insert(newConvo, at: 0)

            return convoId
        } catch {
            print("⚠️ [Messaging] startConversation failed: \(error.localizedDescription)")
            return convoId
        }
    }

    /// Convenience: start conversation from a TalentProfile (producer initiating)
    func startConversation(with talent: TalentProfile) async -> String {
        guard let uid = FirebaseService.shared.currentUserID else { return "" }

        // Fetch producer profile for name
        let producer = await FirebaseService.shared.fetchProducerProfile()
        let producerName = producer?.fullName ?? "Producer"
        let producerPhoto = producer?.profilePhotoURL

        let initials = talent.fullName.split(separator: " ")
            .compactMap { $0.first }.map(String.init).joined()

        return await startConversation(
            talentId: talent.id,
            talentName: talent.fullName,
            talentInitials: String(initials.prefix(2)),
            talentFameTier: talent.fameTier,
            talentPhotoURL: talent.profilePhotoURL,
            producerId: uid,
            producerName: producerName,
            producerPhotoURL: producerPhoto,
            currentUserType: .producer
        )
    }

    /// Convenience: start conversation between two talents
    func startTalentConversation(sender: TalentProfile, recipient: TalentProfile) async -> String {
        // In talent-to-talent, we use the sender as "producer" role for ID ordering purposes
        // The conversation schema still stores proper talentId/producerId
        let senderInitials = sender.fullName.split(separator: " ")
            .compactMap { $0.first }.map(String.init).joined()
        let recipientInitials = recipient.fullName.split(separator: " ")
            .compactMap { $0.first }.map(String.init).joined()

        // Use the alphabetically first as talentId, second as producerId for consistency
        let ids = [sender.id, recipient.id].sorted()
        let isSenderFirst = ids[0] == sender.id

        return await startConversation(
            talentId: ids[0],
            talentName: isSenderFirst ? sender.fullName : recipient.fullName,
            talentInitials: String((isSenderFirst ? senderInitials : recipientInitials).prefix(2)),
            talentFameTier: isSenderFirst ? sender.fameTier : recipient.fameTier,
            talentPhotoURL: isSenderFirst ? sender.profilePhotoURL : recipient.profilePhotoURL,
            producerId: ids[1],
            producerName: isSenderFirst ? recipient.fullName : sender.fullName,
            producerPhotoURL: isSenderFirst ? recipient.profilePhotoURL : sender.profilePhotoURL,
            currentUserType: .talent
        )
    }

    // MARK: - Send Media

    func sendMedia(url: URL, mediaType: MessageMediaType, in conversation: Conversation, senderType: UserType) {
        guard let uid = FirebaseService.shared.currentUserID else { return }

        let db = Firestore.firestore()
        let msgRef = db.collection("conversations").document(conversation.id)
            .collection("messages").document()

        let now = Date()
        let senderName = senderType == .producer ? conversation.producerName : conversation.talentName
        let contentPreview = mediaType == .image ? "Photo" : "Video"
        let mimeType = mediaType == .image ? "image/jpeg" : "video/mp4"

        Task {
            do {
                let fileData = try Data(contentsOf: url)
                let remoteURL = try await MediaUploadService.shared.uploadMessageMedia(
                    senderId: uid,
                    data: fileData,
                    mimeType: mimeType
                )

                let msgData: [String: Any] = [
                    "senderId": uid,
                    "senderName": senderName,
                    "senderType": senderType.rawValue,
                    "content": contentPreview,
                    "mediaURL": remoteURL,
                    "mediaType": mediaType.rawValue,
                    "createdAt": Timestamp(date: now)
                ]

                try await msgRef.setData(msgData)

                var updateData: [String: Any] = [
                    "lastMessageText": contentPreview,
                    "lastMessageSenderId": uid,
                    "lastMessageAt": Timestamp(date: now)
                ]
                if !conversation.deletedBy.isEmpty {
                    updateData["deletedBy"] = [] as [String]
                }
                try await db.collection("conversations").document(conversation.id).updateData(updateData)

                print("✅ [Messaging] Media message sent")
            } catch {
                print("⚠️ [Messaging] Send media failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Delete Conversation (soft delete)

    func deleteConversation(_ conversation: Conversation) {
        guard let uid = FirebaseService.shared.currentUserID else { return }

        // Remove locally
        conversations.removeAll { $0.id == conversation.id }

        // Soft delete in Firestore
        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("conversations").document(conversation.id).updateData([
                    "deletedBy": FieldValue.arrayUnion([uid])
                ])
                print("✅ [Messaging] Soft-deleted conversation \(conversation.id)")
            } catch {
                print("⚠️ [Messaging] Delete conversation failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Delete Message

    func deleteMessage(_ message: Message, in conversation: Conversation) {
        // Remove locally
        currentMessages.removeAll { $0.id == message.id }

        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("conversations").document(conversation.id)
                    .collection("messages").document(message.id).delete()

                // If this was the last message, update conversation metadata
                if let lastMsg = currentMessages.last {
                    try await db.collection("conversations").document(conversation.id).updateData([
                        "lastMessageText": lastMsg.content,
                        "lastMessageSenderId": lastMsg.senderId,
                        "lastMessageAt": Timestamp(date: lastMsg.createdAt)
                    ])
                } else {
                    try await db.collection("conversations").document(conversation.id).updateData([
                        "lastMessageText": "",
                        "lastMessageSenderId": "",
                        "lastMessageAt": Timestamp(date: conversation.createdAt)
                    ])
                }
                print("✅ [Messaging] Deleted message \(message.id)")
            } catch {
                print("⚠️ [Messaging] Delete message failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Mark As Read

    func markAsRead(_ conversation: Conversation) {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let isTalent = uid == conversation.talentId
        let currentUnread = isTalent ? conversation.unreadCountForTalent : conversation.unreadCountForProducer
        guard currentUnread > 0 else { return }

        let now = Date()
        let readField = isTalent ? "lastReadAtTalent" : "lastReadAtProducer"
        let countField = isTalent ? "unreadCountForTalent" : "unreadCountForProducer"

        // Update local state immediately
        if let idx = conversations.firstIndex(where: { $0.id == conversation.id }) {
            if isTalent {
                conversations[idx].lastReadAtTalent = now
                conversations[idx].unreadCountForTalent = 0
            } else {
                conversations[idx].lastReadAtProducer = now
                conversations[idx].unreadCountForProducer = 0
            }
        }

        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("conversations").document(conversation.id)
                    .updateData([
                        readField: Timestamp(date: now),
                        countField: 0
                    ])
            } catch {
                print("⚠️ [Messaging] markAsRead failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Auto-Delete Read Messages

    /// Deletes all messages in a conversation after the user leaves the chat.
    /// The conversation itself remains so the contact stays visible in the list.
    func autoDeleteReadMessages(in conversation: Conversation) {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let messagesToDelete = currentMessages
        guard !messagesToDelete.isEmpty else { return }

        // Clear local messages immediately
        currentMessages = []

        let db = Firestore.firestore()
        let convoRef = db.collection("conversations").document(conversation.id)

        Task {
            do {
                // Batch delete all messages
                let messagesSnap = try await convoRef.collection("messages").getDocuments()
                let batch = db.batch()
                for doc in messagesSnap.documents {
                    batch.deleteDocument(doc.reference)
                }

                // Clear last message text on conversation doc
                batch.updateData([
                    "lastMessageText": "",
                    "lastMessageSenderId": "",
                    "unreadCountForTalent": 0,
                    "unreadCountForProducer": 0
                ], forDocument: convoRef)

                try await batch.commit()

                // Update local conversation
                if let idx = conversations.firstIndex(where: { $0.id == conversation.id }) {
                    conversations[idx].lastMessageText = ""
                    conversations[idx].lastMessageSenderId = ""
                    conversations[idx].unreadCountForTalent = 0
                    conversations[idx].unreadCountForProducer = 0
                }

                print("✅ [Messaging] Auto-deleted \(messagesSnap.documents.count) messages in \(conversation.id)")
            } catch {
                print("⚠️ [Messaging] Auto-delete failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Block / Report

    func block(userId: String) {
        blockedUserIDs.insert(userId)
        conversations.removeAll { $0.talentId == userId || $0.producerId == userId }

        // Sync to private profile
        ProfileStore.shared.privateProfile.blockedUserIDs = Array(blockedUserIDs)
        ProfileStore.shared.savePrivateProfile()

        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("users").document(uid).collection("blocked").document(userId).setData([
                    "blockedAt": FieldValue.serverTimestamp()
                ])
                print("✅ [Block] \(userId) blocked")
            } catch {
                print("⚠️ [Block] Firestore write failed: \(error.localizedDescription)")
            }
        }
    }

    func unblock(userId: String) {
        blockedUserIDs.remove(userId)

        // Sync to private profile
        ProfileStore.shared.privateProfile.blockedUserIDs = Array(blockedUserIDs)
        ProfileStore.shared.savePrivateProfile()

        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("users").document(uid).collection("blocked").document(userId).delete()
                print("✅ [Block] \(userId) unblocked")
            } catch {
                print("⚠️ [Block] Firestore delete failed: \(error.localizedDescription)")
            }
        }
    }

    func isBlocked(_ userId: String) -> Bool {
        blockedUserIDs.contains(userId)
    }

    // MARK: - DM Permission Check

    /// Check if sender can DM recipient based on recipient's allowDMFrom setting
    func canSendDM(senderUID: String, senderType: UserType, recipientProfile: TalentProfile) -> Bool {
        // Blocked users cannot DM
        if recipientProfile.id == senderUID { return false }

        switch recipientProfile.allowDMFrom {
        case .anyone:
            return true
        case .followersOnly:
            // Sender must follow the recipient (recipient has sender in their followers)
            return FollowService.shared.followers.contains(senderUID) ||
                   senderType == .producer // producers can DM if setting allows followers
        case .mutualOnly:
            return FollowService.shared.isMutual(with: recipientProfile.id)
        case .nobody:
            return false
        }
    }

    /// Check if sender can DM a producer based on ProducerProfilePrivate.allowDMFrom
    func canSendDMToProducer(senderUID: String, senderType: UserType) -> Bool {
        let setting = ProducerStore.shared.privateProfile.allowDMFrom
        switch setting {
        case .anyone:
            return true
        case .followersOnly, .mutualOnly:
            return senderType == .producer
        case .nobody:
            return false
        }
    }

    /// Async version that fetches recipient's profile from Firestore for cross-user checks
    func canSendDM(from senderUID: String, senderType: UserType, to recipientUID: String) async -> Bool {
        // Try talent profile first
        if let profile = await FirebaseService.shared.fetchTalentProfile(uid: recipientUID) {
            return canSendDM(senderUID: senderUID, senderType: senderType, recipientProfile: profile)
        }
        // If not a talent, check producer DM settings
        return canSendDMToProducer(senderUID: senderUID, senderType: senderType)
    }

    func report(conversation: Conversation, reason: ReportReason) {
        reportedConversationIDs.insert(conversation.id)

        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()

        // Determine who is being reported (the other participant)
        let reportedId = conversation.talentId == uid ? conversation.producerId : conversation.talentId
        let reportedName = conversation.talentId == uid ? conversation.producerName : conversation.talentName

        let data: [String: Any] = [
            "reporterUID": uid,
            "reportedUserId": reportedId,
            "reportedUserName": reportedName,
            "reason": reason.rawValue,
            "createdAt": FieldValue.serverTimestamp()
        ]
        Task {
            do {
                try await db.collection("reports").addDocument(data: data)
                print("✅ [Report] Saved → \(reportedName) for \(reason.rawValue)")
            } catch {
                print("⚠️ [Report] Firestore write failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Init

    private init() {
        // Load blocked users from Firestore
        Task { @MainActor in
            await loadBlockedUsers()
        }
        NotificationCenter.default.addObserver(
            forName: .tsSignOut, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.stopListeners() }
        }
    }

    // Read state is now embedded in conversation docs (lastReadAtTalent / lastReadAtProducer)

    // MARK: - Blocked Users

    private func loadBlockedUsers() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            let snapshot = try await db.collection("users").document(uid).collection("blocked").getDocuments()
            blockedUserIDs = Set(snapshot.documents.map(\.documentID))
        } catch {
            print("⚠️ [Messaging] Load blocked users failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Parsing

    private static func parseConversation(id: String, data: [String: Any], currentUID: String) -> Conversation? {
        guard let participantIds = data["participantIds"] as? [String] else { return nil }

        let talentId = data["talentId"] as? String ?? ""
        let talentName = data["talentName"] as? String ?? "Unknown"
        let talentInitials = data["talentAvatarInitials"] as? String ?? String(talentName.prefix(2))
        let talentFameTierStr = data["talentFameTier"] as? String ?? FameTier.undiscovered.rawValue
        let talentFameTier = FameTier(rawValue: talentFameTierStr) ?? .undiscovered
        let talentPhotoURL = data["talentPhotoURL"] as? String
        let producerId = data["producerId"] as? String ?? ""
        let producerName = data["producerName"] as? String ?? "Unknown"
        let producerPhotoURL = data["producerPhotoURL"] as? String

        let lastMessageText = data["lastMessageText"] as? String ?? ""
        let lastMessageSenderId = data["lastMessageSenderId"] as? String ?? ""
        let lastMessageAt = (data["lastMessageAt"] as? Timestamp)?.dateValue() ?? Date()
        let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? Date()
        let deletedBy = data["deletedBy"] as? [String] ?? []
        let lastReadAtTalent = (data["lastReadAtTalent"] as? Timestamp)?.dateValue()
        let lastReadAtProducer = (data["lastReadAtProducer"] as? Timestamp)?.dateValue()
        let unreadCountForTalent = data["unreadCountForTalent"] as? Int ?? 0
        let unreadCountForProducer = data["unreadCountForProducer"] as? Int ?? 0

        return Conversation(
            id: id,
            participantIds: participantIds,
            talentId: talentId,
            talentName: talentName,
            talentAvatarInitials: talentInitials,
            talentFameTier: talentFameTier,
            talentPhotoURL: talentPhotoURL,
            producerId: producerId,
            producerName: producerName,
            producerPhotoURL: producerPhotoURL,
            lastMessageText: lastMessageText,
            lastMessageSenderId: lastMessageSenderId,
            lastMessageAt: lastMessageAt,
            createdAt: createdAt,
            deletedBy: deletedBy,
            lastReadAtTalent: lastReadAtTalent,
            lastReadAtProducer: lastReadAtProducer,
            unreadCountForTalent: unreadCountForTalent,
            unreadCountForProducer: unreadCountForProducer
        )
    }

    private static func parseMessage(id: String, data: [String: Any]) -> Message? {
        guard let senderId = data["senderId"] as? String,
              let content = data["content"] as? String else { return nil }

        let senderName = data["senderName"] as? String ?? ""
        let senderType = data["senderType"] as? String ?? "talent"
        let mediaURL = data["mediaURL"] as? String
        let mediaTypeStr = data["mediaType"] as? String ?? "none"
        let mediaType = MessageMediaType(rawValue: mediaTypeStr) ?? .none
        let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? Date()

        return Message(
            id: id,
            senderId: senderId,
            senderName: senderName,
            senderType: senderType,
            content: content,
            createdAt: createdAt,
            mediaURL: mediaURL,
            mediaType: mediaType
        )
    }
}

// MARK: - Date Formatting Helper

extension Date {
    var messageTimeString: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: self)
        } else if calendar.isDateInYesterday(self) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d"
            return formatter.string(from: self)
        }
    }
}
