// MessagingView.swift
// TalentSource
// Messaging System UI — Producer ↔ Talent

import SwiftUI
import AVKit
import PhotosUI

// MARK: - Main Messaging View

struct MessagingView: View {
    @EnvironmentObject private var vm: MessagingViewModel
    @State private var showConversation: Conversation?

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    searchBar

                    if vm.filteredConversations.isEmpty {
                        emptyState
                    } else {
                        conversationList
                    }
                }
            }
            .navigationTitle(lz("messages"))
            .navigationBarTitleDisplayMode(.large)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                if vm.totalUnread > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Badge(count: vm.totalUnread)
                    }
                }
            }
            .navigationDestination(item: $showConversation) { convo in
                ChatDetailView(conversation: convo, vm: vm)
            }
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(TSTheme.textTertiary)
            TextField("", text: $vm.searchText,
                      prompt: Text(lz("search_conversations"))
                        .foregroundColor(TSTheme.textTertiary))
                .foregroundColor(TSTheme.textPrimary)
                .font(TSTheme.Font.body)
            if !vm.searchText.isEmpty {
                Button { vm.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(TSTheme.textTertiary)
                }
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.top, TSTheme.Spacing.md)
        .padding(.bottom, TSTheme.Spacing.sm)
    }

    // MARK: - Conversation List

    private var conversationList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                // filteredConversations sıralamayı yapar ama içeriği her zaman
                // vm.conversations'dan taze çekiyoruz, böylece stale struct riski sıfır.
                ForEach(vm.filteredConversations) { sorted in
                    let conversation = vm.conversations.first { $0.id == sorted.id } ?? sorted
                    let unread = vm.unreadCount(for: conversation)

                    Button {
                        showConversation = conversation
                    } label: {
                        ConversationRowView(conversation: conversation, unreadCount: unread)
                            .id("\(conversation.id)-\(conversation.lastMessageText)-\(conversation.lastMessageAt.timeIntervalSince1970)")
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            vm.deleteConversation(conversation)
                        } label: {
                            Label(lz("delete"), systemImage: "trash")
                        }
                    }

                    Divider()
                        .background(TSTheme.border)
                        .padding(.leading, 76)
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: TSTheme.Spacing.lg) {
            Spacer()
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 56))
                .foregroundColor(TSTheme.textTertiary)
            Text(lz("no_conversations"))
                .font(TSTheme.Font.title2)
                .foregroundColor(TSTheme.textSecondary)
            Text(lz("no_conversations_desc"))
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textTertiary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.horizontal, TSTheme.Spacing.xl)
    }
}

// MARK: - Conversation Row

struct ConversationRowView: View {
    let conversation: Conversation
    let unreadCount: Int   // vm.unreadCount(for:) ile hesaplandi
    private var currentUID: String? { FirebaseService.shared.currentUserID }

    var body: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            AvatarCircle(
                initials: conversation.otherInitials(currentUID: currentUID),
                tier: conversation.talentFameTier,
                size: 52,
                photoURL: conversation.otherPhotoURL(currentUID: currentUID)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(conversation.otherName(currentUID: currentUID))
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(conversation.lastMessageAt.messageTimeString)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(unreadCount > 0 ? TSTheme.accent : TSTheme.textTertiary)
                }

                HStack {
                    lastMessagePreview
                    Spacer()
                    if unreadCount > 0 {
                        Badge(count: unreadCount)
                    }
                }
            }
        }
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.vertical, TSTheme.Spacing.md)
        .background(unreadCount > 0 ? TSTheme.accent.opacity(0.04) : Color.clear)
    }

    @ViewBuilder
    private var lastMessagePreview: some View {
        if !conversation.lastMessageText.isEmpty {
            Group {
                if conversation.lastMessageSenderId == FirebaseService.shared.currentUserID {
                    Text(lz("you_prefix") + conversation.lastMessageText)
                        .foregroundColor(TSTheme.textSecondary)
                } else {
                    Text(conversation.lastMessageText)
                        .foregroundColor(unreadCount > 0 ? TSTheme.textPrimary : TSTheme.textSecondary)
                        .fontWeight(unreadCount > 0 ? .medium : .regular)
                }
            }
            .font(TSTheme.Font.body)
            .lineLimit(1)
        } else {
            Text(lz("no_messages_yet"))
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textTertiary)
        }
    }
}

// MARK: - Chat Detail View

struct ChatDetailView: View {
    let conversation: Conversation
    @ObservedObject var vm: MessagingViewModel
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isInputFocused: Bool
    @State private var showTalentProfile   = false
    @State private var showReportSheet     = false
    @State private var showBlockConfirm    = false
    @State private var showMediaPicker     = false
    @State private var showVideoPicker     = false
    @State private var selectedMediaItem: PhotosPickerItem? = nil
    @State private var selectedVideoItem: PhotosPickerItem? = nil
    @State private var messageToDelete: Message? = nil
    @State private var showDeleteConfirm   = false
    @State private var fullscreenMedia: Message? = nil
    @State private var mediaPickerType: MessageMediaType = .image

    private var currentConvo: Conversation? {
        vm.conversations.first { $0.id == conversation.id }
    }

    private var isCurrentUser: (Message) -> Bool {
        { message in message.senderId == FirebaseService.shared.currentUserID }
    }

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                messageList
                    .onTapGesture { isInputFocused = false }
                inputBar
            }
        }
        .navigationTitle(conversation.otherName(currentUID: FirebaseService.shared.currentUserID))
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $fullscreenMedia) { msg in
            FullscreenMediaView(message: msg)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 4) {
                    talentInfoButton
                    Menu {
                        Button(role: .destructive) { showReportSheet = true } label: {
                            Label(lz("report_user"), systemImage: "exclamationmark.bubble")
                        }
                        Button(role: .destructive) { showBlockConfirm = true } label: {
                            Label(lz("block_user"), systemImage: "hand.raised")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
        .confirmationDialog(lz("block_user"), isPresented: $showBlockConfirm, titleVisibility: .visible) {
            Button(lz("block_confirm"), role: .destructive) {
                let otherUserId = conversation.talentId == FirebaseService.shared.currentUserID
                    ? conversation.producerId : conversation.talentId
                vm.block(userId: otherUserId)
                dismiss()
            }
            Button(lz("cancel"), role: .cancel) {}
        } message: {
            Text(lz("block_message"))
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(conversation: conversation, vm: vm)
        }
        .sheet(isPresented: $showTalentProfile) {
            if authVM.currentUserType == .producer {
                ConversationProfilePlaceholder(
                    name: conversation.talentName,
                    subtitle: "Talent",
                    initials: conversation.talentAvatarInitials
                )
            } else {
                ConversationProfilePlaceholder(
                    name: conversation.producerName,
                    subtitle: "Producer",
                    initials: String(conversation.producerName.prefix(1))
                )
            }
        }
        .onAppear {
            vm.startMessageListener(conversationId: conversation.id)
            vm.markAsRead(conversation)
        }
        .onDisappear {
            let convo = currentConvo ?? conversation
            vm.autoDeleteReadMessages(in: convo)
            vm.stopMessageListener()
        }
    }

    // MARK: - Message List

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: TSTheme.Spacing.sm) {
                    if let first = vm.currentMessages.first {
                        DateDivider(date: first.timestamp)
                    }

                    ForEach(vm.currentMessages) { message in
                        let convo = currentConvo ?? conversation
                        let isMine = isCurrentUser(message)
                        MessageBubble(
                            message: message,
                            isFromCurrentUser: isMine,
                            isRead: true,
                            senderPhotoURL: !isMine ? conversation.otherPhotoURL(currentUID: FirebaseService.shared.currentUserID) : nil,
                            onDelete: {
                                vm.deleteMessage(message, in: convo)
                            },
                            onTapMedia: { msg in
                                fullscreenMedia = msg
                            }
                        )
                        .id(message.id)
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.lg)
                .padding(.vertical, TSTheme.Spacing.md)
                .padding(.bottom, 8)
            }
            .onChange(of: vm.currentMessages.count) { _, newCount in
                guard newCount > 0, let lastMsg = vm.currentMessages.last else { return }
                withAnimation(.easeOut(duration: 0.3)) {
                    proxy.scrollTo(lastMsg.id, anchor: .bottom)
                }
                vm.markAsRead(conversation)
            }
            .onAppear {
                if let lastMsg = vm.currentMessages.last {
                    proxy.scrollTo(lastMsg.id, anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Input Bar

    private var inputBar: some View {
        VStack(spacing: 0) {
            Divider().background(TSTheme.border)

            HStack(alignment: .bottom, spacing: 10) {
                // Media picker button
                Menu {
                    Button {
                        mediaPickerType = .image
                        showMediaPicker = true
                    } label: {
                        Label(lz("send_photo"), systemImage: "photo")
                    }
                    Button {
                        mediaPickerType = .video
                        showVideoPicker = true
                    } label: {
                        Label(lz("send_video"), systemImage: "video")
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(TSTheme.textTertiary)
                }
                .padding(.bottom, 4)

                TextField("", text: $vm.messageText,
                          prompt: Text(lz("type_message"))
                            .foregroundColor(TSTheme.textTertiary),
                          axis: .vertical)
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textPrimary)
                    .lineLimit(1...5)
                    .focused($isInputFocused)
                    .padding(.horizontal, TSTheme.Spacing.md)
                    .padding(.vertical, 10)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.full)

                Button {
                    let convo = currentConvo ?? conversation
                    let senderType = authVM.currentUserType ?? .talent
                    let senderName = senderType == .producer ? convo.producerName : convo.talentName
                    vm.sendMessage(in: convo, from: senderName, senderType: senderType)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 36))
                        .foregroundColor(
                            vm.messageText.trimmingCharacters(in: .whitespaces).isEmpty
                                ? TSTheme.textTertiary
                                : TSTheme.accent
                        )
                }
                .disabled(vm.messageText.trimmingCharacters(in: .whitespaces).isEmpty)
                .animation(.easeInOut(duration: 0.15), value: vm.messageText)
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.vertical, TSTheme.Spacing.md)
            .background(TSTheme.surfacePrimary.opacity(0.8))
        }
        .background(.ultraThinMaterial)
        .photosPicker(isPresented: $showMediaPicker,
                      selection: $selectedMediaItem,
                      matching: .images,
                      photoLibrary: .shared())
        .photosPicker(isPresented: $showVideoPicker,
                      selection: $selectedVideoItem,
                      matching: .videos,
                      photoLibrary: .shared())
        .onChange(of: selectedMediaItem) { _, item in
            guard let item, let convo = currentConvo else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let url = saveMediaToTemp(data: data, ext: "jpg") {
                    vm.sendMedia(url: url, mediaType: .image, in: convo, senderType: authVM.currentUserType ?? .talent)
                }
                selectedMediaItem = nil
            }
        }
        .onChange(of: selectedVideoItem) { _, item in
            guard let item, let convo = currentConvo else { return }
            Task {
                if let movie = try? await item.loadTransferable(type: SelfTapeTransferable.self) {
                    vm.sendMedia(url: movie.url, mediaType: .video, in: convo, senderType: authVM.currentUserType ?? .talent)
                }
                selectedVideoItem = nil
            }
        }
    }

    private var talentInfoButton: some View {
        Button { showTalentProfile = true } label: {
            AvatarCircle(
                initials: conversation.otherInitials(currentUID: FirebaseService.shared.currentUserID),
                tier: conversation.talentFameTier,
                size: 32,
                photoURL: conversation.otherPhotoURL(currentUID: FirebaseService.shared.currentUserID)
            )
        }
    }

    private func saveMediaToTemp(data: Data, ext: String) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "." + ext)
        try? data.write(to: url)
        return url
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: Message
    let isFromCurrentUser: Bool
    let isRead: Bool
    var senderPhotoURL: String? = nil
    var onDelete: (() -> Void)? = nil
    var onTapMedia: ((Message) -> Void)? = nil

    @State private var showDeleteAction = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isFromCurrentUser { Spacer(minLength: 60) }

            if !isFromCurrentUser {
                AvatarCircle(
                    initials: String(message.senderName.prefix(2)),
                    tier: .rising,
                    size: 28,
                    photoURL: senderPhotoURL
                )
            }

            VStack(alignment: isFromCurrentUser ? .trailing : .leading, spacing: 3) {
                // ── Bubble content ──────────────────────────────────────
                Group {
                    if message.mediaType == .image, let urlStr = message.mediaURL {
                        // Photo bubble
                        mediaThumbnail(urlStr: urlStr, isVideo: false)
                    } else if message.mediaType == .video, let urlStr = message.mediaURL {
                        // Video bubble
                        mediaThumbnail(urlStr: urlStr, isVideo: true)
                    } else {
                        // Text bubble
                        Text(message.content)
                            .font(TSTheme.Font.body)
                            .foregroundColor(isFromCurrentUser ? .white : TSTheme.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(isFromCurrentUser ? TSTheme.accent : TSTheme.surfaceSecondary)
                            .clipShape(BubbleShape(isFromCurrentUser: isFromCurrentUser))
                    }
                }
                .onTapGesture {
                    if message.mediaType != .none { onTapMedia?(message) }
                }
                .contextMenu {
                    if isFromCurrentUser {
                        Button(role: .destructive) {
                            onDelete?()
                        } label: {
                            Label(lz("delete_message"), systemImage: "trash")
                        }
                    }
                }

                // ── Timestamp + read ────────────────────────────────────
                HStack(spacing: 4) {
                    Text(message.timestamp.messageTimeString)
                        .font(.system(size: 10))
                        .foregroundColor(TSTheme.textTertiary)

                    if isFromCurrentUser {
                        Image(systemName: isRead ? "checkmark.circle.fill" : "checkmark.circle")
                            .font(.system(size: 10))
                            .foregroundColor(isRead ? TSTheme.success : TSTheme.textTertiary)
                    }
                }
            }

            if !isFromCurrentUser { Spacer(minLength: 60) }
        }
    }

    @ViewBuilder
    private func mediaThumbnail(urlStr: String, isVideo: Bool) -> some View {
        ZStack {
            if let url = URL(string: urlStr), url.isSafe {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                            .frame(width: 200, height: 160)
                            .clipped()
                    default:
                        Rectangle()
                            .fill(isFromCurrentUser ? TSTheme.accent.opacity(0.5) : TSTheme.surfaceSecondary)
                            .frame(width: 200, height: 160)
                            .overlay(ProgressView())
                    }
                }
            } else {
                // Local file
                Rectangle()
                    .fill(isFromCurrentUser ? TSTheme.accent.opacity(0.5) : TSTheme.surfaceSecondary)
                    .frame(width: 200, height: 160)
            }

            if isVideo {
                Circle()
                    .fill(.black.opacity(0.45))
                    .frame(width: 44, height: 44)
                Image(systemName: "play.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.white)
                    .offset(x: 2)
            }
        }
        .frame(width: 200, height: 160)
        .clipShape(BubbleShape(isFromCurrentUser: isFromCurrentUser))
        .overlay(BubbleShape(isFromCurrentUser: isFromCurrentUser)
            .stroke(isFromCurrentUser ? TSTheme.accent.opacity(0.3) : TSTheme.border, lineWidth: 0.5))
    }
}

// MARK: - Bubble Shape

struct BubbleShape: Shape {
    let isFromCurrentUser: Bool
    let cornerRadius: CGFloat = 18

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        return path
    }
}

// MARK: - Date Divider

struct DateDivider: View {
    let date: Date

    var body: some View {
        HStack {
            Rectangle().fill(TSTheme.border).frame(height: 0.5)
            Text(date.formatted(date: .abbreviated, time: .omitted))
                .font(TSTheme.Font.micro)
                .foregroundColor(TSTheme.textTertiary)
                .padding(.horizontal, 8)
            Rectangle().fill(TSTheme.border).frame(height: 0.5)
        }
        .padding(.vertical, TSTheme.Spacing.sm)
    }
}

// MARK: - Avatar Circle Component

struct AvatarCircle: View {
    let initials: String
    let tier: FameTier
    let size: CGFloat
    var photoURL: String? = nil

    var body: some View {
        ZStack {
            Circle()
                .fill(tier.color.opacity(0.2))
                .frame(width: size, height: size)
            Circle()
                .stroke(tier.color.opacity(0.5), lineWidth: 1.5)
                .frame(width: size, height: size)

            if let urlStr = photoURL,
               !urlStr.hasPrefix("local://"),
               let url = URL(string: urlStr),
               url.scheme == "http" || url.scheme == "https" {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: size, height: size)
                            .clipShape(Circle())
                    case .failure, .empty:
                        Text(initials)
                            .font(.system(size: size * 0.35, weight: .bold))
                            .foregroundColor(tier.color)
                    @unknown default:
                        ProgressView()
                    }
                }
            } else {
                Text(initials)
                    .font(.system(size: size * 0.35, weight: .bold))
                    .foregroundColor(tier.color)
            }
        }
    }
}

// MARK: - Badge Component

struct Badge: View {
    let count: Int

    var body: some View {
        Text("\(min(count, 99))\(count > 99 ? "+" : "")")
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, count > 9 ? 6 : 0)
            .frame(minWidth: 20, minHeight: 20)
            .background(TSTheme.accent)
            .clipShape(Capsule())
    }
}

// MARK: - UserType Avatar Color Extension

extension UserType {
    var avatarColor: Color {
        switch self {
        case .talent:   return TSTheme.accent
        case .producer: return TSTheme.info
        }
    }
}

// MARK: - Conversation Identifiable for NavigationDestination

extension Conversation: Hashable {
    static func == (lhs: Conversation, rhs: Conversation) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Quick Message Sheet (from TalentDetail)

struct QuickMessageSheet: View {
    let talent: TalentProfile
    @EnvironmentObject private var vm: MessagingViewModel
    @State private var messageText: String = ""
    @State private var isSent: Bool = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if isSent { sentConfirmation } else { composeView }
            }
            .navigationTitle(lz("new_message"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(lz("cancel")) { dismiss() }.foregroundColor(TSTheme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("send")) { sendMessage() }
                        .foregroundColor(messageText.trimmingCharacters(in: .whitespaces).isEmpty
                            ? TSTheme.textTertiary : TSTheme.accent)
                        .fontWeight(.semibold)
                        .disabled(messageText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(TSTheme.surfacePrimary)
    }

    private var composeView: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            HStack(spacing: TSTheme.Spacing.md) {
                AvatarCircle(
                    initials: String(talent.fullName.split(separator: " ")
                        .compactMap { $0.first }.map(String.init).joined().prefix(2)),
                    tier: talent.fameTier,
                    size: 48,
                    photoURL: talent.profilePhotoURL
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(talent.fullName).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                    Text(talent.fameTier.rawValue).font(TSTheme.Font.caption).foregroundColor(talent.fameTier.color)
                }
                Spacer()
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.top, TSTheme.Spacing.lg)

            Divider().background(TSTheme.border).padding(.horizontal, TSTheme.Spacing.lg)

            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                Text(lz("quick_templates"))
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    .padding(.horizontal, TSTheme.Spacing.lg)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.sm) {
                        ForEach(quickTemplates, id: \.self) { template in
                            Button { messageText = template } label: {
                                Text(template)
                                    .font(TSTheme.Font.micro)
                                    .foregroundColor(TSTheme.accent)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(TSTheme.accent.opacity(0.1))
                                    .cornerRadius(TSTheme.Radius.full)
                                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.full)
                                        .stroke(TSTheme.accent.opacity(0.3), lineWidth: 0.5))
                            }
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                }
            }

            TextEditor(text: $messageText)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textPrimary)
                .frame(minHeight: 100)
                .padding(TSTheme.Spacing.md)
                .background(TSTheme.surfaceSecondary)
                .cornerRadius(TSTheme.Radius.md)
                .padding(.horizontal, TSTheme.Spacing.lg)
                .scrollContentBackground(.hidden)
                .overlay(alignment: .topLeading) {
                    if messageText.isEmpty {
                        Text(String(format: lz("write_message"), talent.firstName))
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textTertiary)
                            .padding(.top, TSTheme.Spacing.md + 8)
                            .padding(.leading, TSTheme.Spacing.md + 4)
                            .allowsHitTesting(false)
                    }
                }

            Spacer()
        }
    }

    private var sentConfirmation: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64)).foregroundColor(TSTheme.success)
            Text(lz("message_sent"))
                .font(TSTheme.Font.title).foregroundColor(TSTheme.textPrimary)
            Text(String(format: lz("message_sent_desc"), talent.firstName))
                .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button(lz("done")) { dismiss() }
                .buttonStyle(GlowButtonStyle())
                .padding(.horizontal, TSTheme.Spacing.lg)
                .padding(.bottom, TSTheme.Spacing.xl)
        }
    }

    private var quickTemplates: [String] {
        [
            "Hi \(talent.firstName), I'd love to discuss a project with you.",
            "We have an exciting role that matches your profile.",
            "Are you available for a call this week?"
        ]
    }

    private func sendMessage() {
        let text = messageText
        Task {
            let convoId = await vm.startConversation(with: talent)
            guard !convoId.isEmpty,
                  let convo = vm.conversations.first(where: { $0.id == convoId }) else { return }
            vm.messageText = text
            vm.sendMessage(in: convo, from: convo.producerName, senderType: .producer)
            withAnimation(.spring()) { isSent = true }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            dismiss()
        }
    }
}

// MARK: - Report Sheet

struct ReportSheet: View {
    let conversation: Conversation
    @ObservedObject var vm: MessagingViewModel
    @State private var selectedReason: ReportReason? = nil
    @State private var submitted = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if submitted {
                    VStack(spacing: 20) {
                        Spacer()
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 56))
                            .foregroundColor(TSTheme.success)
                        Text(lz("report_submitted"))
                            .font(TSTheme.Font.title2)
                            .foregroundColor(TSTheme.textPrimary)
                        Text(lz("report_submitted_desc"))
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                        Button(lz("done")) { dismiss() }
                            .buttonStyle(GlowButtonStyle())
                            .padding(.horizontal, 24)
                            .padding(.bottom, 32)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(lz("report_reason_title"))
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textTertiary)
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                            .padding(.bottom, 8)

                        ForEach(ReportReason.allCases, id: \.self) { reason in
                            Button {
                                selectedReason = reason
                            } label: {
                                HStack {
                                    Text(reason.displayName)
                                        .font(TSTheme.Font.body)
                                        .foregroundColor(TSTheme.textPrimary)
                                    Spacer()
                                    if selectedReason == reason {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(TSTheme.accent)
                                    } else {
                                        Circle()
                                            .stroke(TSTheme.border, lineWidth: 1.5)
                                            .frame(width: 22, height: 22)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 14)
                                .background(selectedReason == reason ? TSTheme.accent.opacity(0.05) : Color.clear)
                            }
                            Divider().background(TSTheme.border).padding(.leading, 20)
                        }

                        Spacer()

                        Button {
                            guard let reason = selectedReason else { return }
                            vm.report(conversation: conversation, reason: reason)
                            withAnimation { submitted = true }
                        } label: {
                            Text(lz("submit_report"))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                        .disabled(selectedReason == nil)
                        .opacity(selectedReason == nil ? 0.5 : 1)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationTitle(lz("report_user"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(lz("cancel")) { dismiss() }
                        .foregroundColor(TSTheme.textSecondary)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Fullscreen Media View

struct FullscreenMediaView: View {
    let message: Message
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if message.mediaType == .image, let urlStr = message.mediaURL, let url = URL(string: urlStr), url.isSafe {
                AsyncImage(url: url) { phase in
                    if case .success(let img) = phase {
                        img.resizable().scaledToFit()
                    }
                }
                .ignoresSafeArea()
            } else if message.mediaType == .video, let urlStr = message.mediaURL {
                let url = URL(string: urlStr) ?? URL(fileURLWithPath: urlStr)
                VideoPlayer(player: player ?? AVPlayer(url: url))
                    .ignoresSafeArea()
                    .onAppear {
                        player = AVPlayer(url: url)
                        player?.play()
                    }
                    .onDisappear { player?.pause() }
            }

            VStack {
                HStack {
                    Button {
                        player?.pause()
                        dismiss()
                    } label: {
                        ZStack {
                            Circle().fill(.black.opacity(0.5)).frame(width: 36, height: 36)
                            Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                        }
                    }
                    .padding(.top, 56).padding(.leading, 20)
                    Spacer()
                }
                Spacer()
            }
        }
    }
}

// MARK: - Conversation Profile Placeholder

struct ConversationProfilePlaceholder: View {
    let name: String
    let subtitle: String
    let initials: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: TSTheme.Spacing.xl) {
                    Spacer()
                    ZStack {
                        Circle().fill(TSTheme.accent.opacity(0.12)).frame(width: 110, height: 110)
                        Text(initials.isEmpty ? "?" : initials)
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(TSTheme.accentGradient)
                    }
                    VStack(spacing: 6) {
                        Text(name).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                        Text(subtitle).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                    }
                    VStack(spacing: TSTheme.Spacing.sm) {
                        Image(systemName: "person.crop.circle.badge.clock")
                            .font(.system(size: 32)).foregroundColor(TSTheme.textTertiary)
                        Text(lz("full_profile_firebase"))
                            .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, TSTheme.Spacing.xl)
                    }
                    .padding(TSTheme.Spacing.xl)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .padding(.horizontal, TSTheme.Spacing.xl)
                    Spacer()
                }
            }
            .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(TSTheme.textTertiary).font(.system(size: 20))
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

