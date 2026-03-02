// CastingInviteService.swift
// TalentSource — Casting Invite Management (Producer → Talent)

import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class CastingInviteService: ObservableObject {
    static let shared = CastingInviteService()

    @Published var producerInvites: [CastingInvite] = []    // sent by producer
    @Published var talentInvites: [CastingInvite] = []      // received by talent

    private var producerListener: ListenerRegistration?
    private var talentListener: ListenerRegistration?

    private init() {
        NotificationCenter.default.addObserver(
            forName: .tsSignOut, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.stopListeners() }
        }
    }

    // MARK: - Send Invite

    func sendInvite(_ invite: CastingInvite) async {
        let db = Firestore.firestore()
        guard let data = Self.encode(invite) else { return }
        do {
            try await db.collection("castingCalls").document(invite.castingCallID)
                .collection("invites").document(invite.id).setData(data)

            // Write notification to talent's activity feed
            FollowService.writeActivityItem(
                recipientUID: invite.talentID,
                type: "casting_invite",
                actorName: invite.producerName,
                actorUID: invite.producerID,
                message: "\(invite.producerName) invited you to \(invite.castingCallTitle)",
                relatedID: invite.castingCallID
            )

            // Local push notification
            NotificationService.shared.sendCastingInviteNotification(
                callTitle: invite.castingCallTitle,
                producerName: invite.producerName
            )

            // Track daily invite analytics
            AnalyticsService.shared.trackInviteSent(producerID: invite.producerID)

            print("✅ [CastingInvite] Sent invite to \(invite.talentName) for \(invite.castingCallTitle)")
        } catch {
            print("⚠️ [CastingInvite] Send failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Respond to Invite (Talent side)

    func respondToInvite(inviteID: String, callID: String, accept: Bool) async {
        let db = Firestore.firestore()
        let newStatus: InviteStatus = accept ? .accepted : .declined
        do {
            try await db.collection("castingCalls").document(callID)
                .collection("invites").document(inviteID)
                .updateData([
                    "status": newStatus.rawValue,
                    "respondedAt": Timestamp(date: Date())
                ])

            // Update local state
            if let idx = talentInvites.firstIndex(where: { $0.id == inviteID }) {
                talentInvites[idx].status = newStatus
                talentInvites[idx].respondedAt = Date()
            }

            print("✅ [CastingInvite] Responded: \(newStatus.rawValue)")
        } catch {
            print("⚠️ [CastingInvite] Respond failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Listeners

    func startProducerListener(producerUID: String) {
        producerListener?.remove()
        let db = Firestore.firestore()
        producerListener = db.collectionGroup("invites")
            .whereField("producerID", isEqualTo: producerUID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else { return }
                Task { @MainActor in
                    self.producerInvites = docs.compactMap { Self.decode($0) }
                        .sorted { $0.sentAt > $1.sentAt }
                }
            }
    }

    func startTalentListener(talentUID: String) {
        talentListener?.remove()
        let db = Firestore.firestore()
        talentListener = db.collectionGroup("invites")
            .whereField("talentID", isEqualTo: talentUID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else { return }
                Task { @MainActor in
                    self.talentInvites = docs.compactMap { Self.decode($0) }
                        .sorted { $0.sentAt > $1.sentAt }
                }
            }
    }

    func stopListeners() {
        producerListener?.remove()
        producerListener = nil
        talentListener?.remove()
        talentListener = nil
        producerInvites = []
        talentInvites = []
    }

    // MARK: - Encoding / Decoding

    private static func encode(_ invite: CastingInvite) -> [String: Any]? {
        guard let jsonData = try? JSONEncoder().encode(invite),
              var dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return nil }
        for key in ["sentAt", "respondedAt"] {
            if let epoch = dict[key] as? TimeInterval {
                dict[key] = Timestamp(date: Date(timeIntervalSince1970: epoch))
            }
        }
        return dict
    }

    private static func decode(_ doc: DocumentSnapshot) -> CastingInvite? {
        guard var data = doc.data() else { return nil }
        data = FirebaseService.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
              var invite = try? JSONDecoder().decode(CastingInvite.self, from: jsonData) else { return nil }
        invite.id = doc.documentID
        return invite
    }
}
