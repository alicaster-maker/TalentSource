// FollowService.swift
// TalentSource — Talent-to-Talent Follow System

import SwiftUI
import Combine
import FirebaseFirestore

// MARK: - Follow Request Status

enum FollowStatus: String, Codable {
    case none       // hiç istek yok
    case pending    // istek gönderildi, onay bekleniyor
    case following  // karşılıklı değil, sadece sen takip ediyorsun
    case mutual     // çift taraflı onaylanmış takip
}

// MARK: - Follow Request Model

struct FollowRequest: Identifiable, Codable {
    let id: String
    let fromId: String   // isteği gönderen talent ID
    let fromName: String
    let fromInitials: String
    let toId: String     // isteği alan talent ID
    var status: FollowStatus
    let createdAt: Date

    init(fromId: String, fromName: String, fromInitials: String, toId: String) {
        self.id = UUID().uuidString
        self.fromId = fromId
        self.fromName = fromName
        self.fromInitials = fromInitials
        self.toId = toId
        self.status = .pending
        self.createdAt = Date()
    }
}

// MARK: - FollowService

@MainActor
final class FollowService: ObservableObject {

    static let shared = FollowService()

    // currentUserId → takip ettiği ID'ler (onaylı)
    @Published private(set) var following: Set<String> = []
    // currentUserId'yi takip eden ID'ler (onaylı)
    @Published private(set) var followers: Set<String> = []
    // Bekleyen istekler (currentUser'a gelen)
    @Published private(set) var pendingRequests: [FollowRequest] = []
    // Gönderilen ama henüz onaylanmamış istekler
    @Published private(set) var sentPendingIds: Set<String> = []

    private let kFollowing      = "ts_follow_following"
    private let kFollowers      = "ts_follow_followers"
    private let kPending        = "ts_follow_pending"
    private let kSentPending    = "ts_follow_sent_pending"

    private init() { load() }

    // MARK: - Public API

    func status(for talentId: String) -> FollowStatus {
        let iFollow  = following.contains(talentId)
        let theyFollow = followers.contains(talentId)
        if iFollow && theyFollow { return .mutual }
        if iFollow { return .following }
        if sentPendingIds.contains(talentId) { return .pending }
        return .none
    }

    func followersCount() -> Int { followers.count }
    func followingCount() -> Int { following.count }

    /// Bir talente follow isteği gönder
    func sendRequest(to talent: TalentProfile, from currentTalent: TalentProfile) {
        // Kendi kendini takip etme engeli
        guard talent.id != currentTalent.id else { return }
        guard status(for: talent.id) == .none else { return }

        let request = FollowRequest(
            fromId: currentTalent.id,
            fromName: currentTalent.fullName,
            fromInitials: currentTalent.avatarInitials,
            toId: talent.id
        )
        sentPendingIds.insert(talent.id)
        pendingRequests.append(request)
        save()

        // Persist to Firestore
        let db = Firestore.firestore()
        let data: [String: Any] = [
            "fromId": currentTalent.id,
            "fromName": currentTalent.fullName,
            "fromInitials": currentTalent.avatarInitials,
            "toId": talent.id,
            "status": FollowStatus.pending.rawValue,
            "createdAt": FieldValue.serverTimestamp()
        ]
        Task {
            do {
                try await db.collection("followRequests").document(request.id).setData(data)
                print("✅ [Follow] Request sent → \(talent.id)")
            } catch {
                print("⚠️ [Follow] Firestore write failed: \(error.localizedDescription)")
            }
        }
    }

    func cancelRequest(to talentId: String) {
        let matchingIds = pendingRequests.filter { $0.toId == talentId || $0.fromId == talentId }.map(\.id)
        sentPendingIds.remove(talentId)
        pendingRequests.removeAll { $0.toId == talentId || $0.fromId == talentId }
        save()

        let db = Firestore.firestore()
        Task {
            for reqId in matchingIds {
                try? await db.collection("followRequests").document(reqId).delete()
            }
        }
    }

    /// Accept incoming T→T follow request with atomic counter updates + notifications
    func acceptRequest(_ request: FollowRequest) {
        pendingRequests.removeAll { $0.id == request.id }
        followers.insert(request.fromId)
        save()

        let db = Firestore.firestore()
        Task {
            do {
                guard let uid = FirebaseService.shared.currentUserID else { return }

                // Update follow request status
                try await db.collection("followRequests").document(request.id).updateData([
                    "status": FollowStatus.following.rawValue
                ])

                // Write to followers subcollection (me ← them)
                try await db.collection("users").document(uid).collection("followers").document(request.fromId).setData([
                    "followedAt": FieldValue.serverTimestamp()
                ])
                // Write to following subcollection (them → me)
                try await db.collection("users").document(request.fromId).collection("following").document(uid).setData([
                    "followedAt": FieldValue.serverTimestamp()
                ])

                // Atomic counter increments
                try await db.collection("talent_profiles").document(uid).updateData([
                    "followersCount": FieldValue.increment(Int64(1))
                ])
                try await db.collection("talent_profiles").document(request.fromId).updateData([
                    "followingCount": FieldValue.increment(Int64(1))
                ])

                // Track daily follow analytics
                AnalyticsService.shared.trackFollowGained(talentID: uid)

                // Send follow notification
                NotificationService.shared.sendFollowNotification(fromName: request.fromName)

                // Write activity feed item
                Self.writeActivityItem(
                    recipientUID: uid,
                    type: "follow",
                    actorName: request.fromName,
                    actorUID: request.fromId,
                    message: "\(request.fromName) started following you"
                )

                print("✅ [Follow] Accepted → \(request.fromId)")
            } catch {
                print("⚠️ [Follow] Accept Firestore write failed: \(error.localizedDescription)")
            }
        }
    }

    /// Gelen isteği reddet
    func declineRequest(_ request: FollowRequest) {
        pendingRequests.removeAll { $0.id == request.id }
        sentPendingIds.remove(request.fromId)
        save()

        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("followRequests").document(request.id).delete()
                print("✅ [Follow] Declined → \(request.fromId)")
            } catch {
                print("⚠️ [Follow] Decline Firestore delete failed: \(error.localizedDescription)")
            }
        }
    }

    func unfollow(_ talentId: String) {
        let wasFollowing = following.contains(talentId)
        let wasFollower = followers.contains(talentId)
        following.remove(talentId)
        followers.remove(talentId)
        sentPendingIds.remove(talentId)
        save()

        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("users").document(uid).collection("following").document(talentId).delete()
                try await db.collection("users").document(talentId).collection("followers").document(uid).delete()

                // Atomic counter decrements
                if wasFollowing {
                    try? await db.collection("talent_profiles").document(talentId).updateData([
                        "followersCount": FieldValue.increment(Int64(-1))
                    ])
                    try? await db.collection("talent_profiles").document(uid).updateData([
                        "followingCount": FieldValue.increment(Int64(-1))
                    ])
                }
                if wasFollower {
                    try? await db.collection("talent_profiles").document(uid).updateData([
                        "followersCount": FieldValue.increment(Int64(-1))
                    ])
                    try? await db.collection("talent_profiles").document(talentId).updateData([
                        "followingCount": FieldValue.increment(Int64(-1))
                    ])
                }
                print("✅ [Follow] Unfollowed → \(talentId)")
            } catch {
                print("⚠️ [Follow] Unfollow Firestore delete failed: \(error.localizedDescription)")
            }
        }
    }

    /// Oturum kapatılınca tüm follow state'ini sıfırla
    func resetForSignOut() {
        following = []
        followers = []
        pendingRequests = []
        sentPendingIds = []
        save()
    }

    /// İki kullanıcı karşılıklı takipleşiyor mu?
    func isMutual(with talentId: String) -> Bool {
        status(for: talentId) == .mutual
    }

    // MARK: - Demo: Mock data için bazı kişileri zaten takipte göster
    func loadMockFollowData(currentId: String, mockTalents: [TalentProfile]) {
        guard following.isEmpty && followers.isEmpty else { return }
        // İlk 2 talent zaten mutual takipte
        let others = mockTalents.filter { $0.id != currentId }.prefix(2)
        for t in others {
            following.insert(t.id)
            followers.insert(t.id)
        }
        // 3. talent pending istek göndermiş
        if let third = mockTalents.filter({ $0.id != currentId }).dropFirst(2).first {
            let req = FollowRequest(
                fromId: third.id,
                fromName: third.fullName,
                fromInitials: third.avatarInitials,
                toId: currentId
            )
            pendingRequests = [req]
        }
        save()
    }

    // MARK: - Producer → Talent Follow (instant, no approval)

    func followAsProducer(producerUID: String, talentUID: String) {
        let db = Firestore.firestore()
        Task {
            do {
                // Write to talent's followers subcollection
                try await db.collection("users").document(talentUID).collection("followers").document(producerUID).setData([
                    "followedAt": FieldValue.serverTimestamp(),
                    "followerType": "producer"
                ])
                // Write to producer's following subcollection
                try await db.collection("users").document(producerUID).collection("following").document(talentUID).setData([
                    "followedAt": FieldValue.serverTimestamp(),
                    "followedType": "talent"
                ])
                // Atomic increment on talent's followersCount
                try await db.collection("talent_profiles").document(talentUID).updateData([
                    "followersCount": FieldValue.increment(Int64(1))
                ])
                // Increment producer's followingCount
                try? await db.collection("producers").document(producerUID).updateData([
                    "followingCount": FieldValue.increment(Int64(1))
                ])

                // Track daily follow analytics
                AnalyticsService.shared.trackFollowGained(talentID: talentUID)

                // Write activity item
                Self.writeActivityItem(
                    recipientUID: talentUID,
                    type: "follow",
                    actorName: "A producer",
                    actorUID: producerUID,
                    message: "A producer started following you"
                )

                print("✅ [Follow] Producer \(producerUID) → Talent \(talentUID)")
            } catch {
                print("⚠️ [Follow] Producer follow failed: \(error.localizedDescription)")
            }
        }
    }

    func unfollowAsProducer(producerUID: String, talentUID: String) {
        let db = Firestore.firestore()
        Task {
            do {
                try await db.collection("users").document(talentUID).collection("followers").document(producerUID).delete()
                try await db.collection("users").document(producerUID).collection("following").document(talentUID).delete()
                try await db.collection("talent_profiles").document(talentUID).updateData([
                    "followersCount": FieldValue.increment(Int64(-1))
                ])
                // Decrement producer's followingCount
                try? await db.collection("producers").document(producerUID).updateData([
                    "followingCount": FieldValue.increment(Int64(-1))
                ])
                print("✅ [Follow] Producer unfollowed → \(talentUID)")
            } catch {
                print("⚠️ [Follow] Producer unfollow failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Activity Feed Writer

    static func writeActivityItem(
        recipientUID: String,
        type: String,
        actorName: String,
        actorUID: String,
        message: String,
        relatedID: String? = nil
    ) {
        let db = Firestore.firestore()
        var data: [String: Any] = [
            "type": type,
            "actorName": actorName,
            "actorUID": actorUID,
            "message": message,
            "isRead": false,
            "createdAt": FieldValue.serverTimestamp()
        ]
        if let relatedID { data["relatedID"] = relatedID }
        Task {
            do {
                try await db.collection("users").document(recipientUID).collection("activity").addDocument(data: data)
            } catch {
                print("⚠️ [Activity] Write failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Persistence

    private func load() {
        if let data = UserDefaults.standard.data(forKey: kFollowing),
           let decoded = try? JSONDecoder().decode(Set<String>.self, from: data) {
            following = decoded
        }
        if let data = UserDefaults.standard.data(forKey: kFollowers),
           let decoded = try? JSONDecoder().decode(Set<String>.self, from: data) {
            followers = decoded
        }
        if let data = UserDefaults.standard.data(forKey: kPending),
           let decoded = try? JSONDecoder().decode([FollowRequest].self, from: data) {
            pendingRequests = decoded
        }
        if let data = UserDefaults.standard.data(forKey: kSentPending),
           let decoded = try? JSONDecoder().decode(Set<String>.self, from: data) {
            sentPendingIds = decoded
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(following) { UserDefaults.standard.set(data, forKey: kFollowing) }
        if let data = try? JSONEncoder().encode(followers) { UserDefaults.standard.set(data, forKey: kFollowers) }
        if let data = try? JSONEncoder().encode(pendingRequests) { UserDefaults.standard.set(data, forKey: kPending) }
        if let data = try? JSONEncoder().encode(sentPendingIds) { UserDefaults.standard.set(data, forKey: kSentPending) }
    }
}
