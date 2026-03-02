// NotificationCenterViewModel.swift
// TalentSource — In-app notification center (activity feed)

import SwiftUI
import Combine
import FirebaseFirestore

struct ActivityItem: Identifiable {
    let id: String
    let type: String          // follow, profile_saved, application_status
    let actorName: String
    let actorUID: String
    let message: String
    let relatedID: String?
    let isRead: Bool
    let createdAt: Date
}

@MainActor
final class NotificationCenterViewModel: ObservableObject {

    @Published var items: [ActivityItem] = []
    @Published var unreadCount: Int = 0

    private var listener: ListenerRegistration?

    func startListener() {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()

        listener = db.collection("users").document(uid)
            .collection("activity")
            .order(by: "createdAt", descending: true)
            .limit(to: 50)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else { return }
                self.items = docs.compactMap { doc -> ActivityItem? in
                    let data = doc.data()
                    guard let type = data["type"] as? String,
                          let actorName = data["actorName"] as? String,
                          let message = data["message"] as? String else { return nil }

                    let createdAt: Date
                    if let ts = data["createdAt"] as? Timestamp {
                        createdAt = ts.dateValue()
                    } else {
                        createdAt = Date()
                    }

                    return ActivityItem(
                        id: doc.documentID,
                        type: type,
                        actorName: actorName,
                        actorUID: data["actorUID"] as? String ?? "",
                        message: message,
                        relatedID: data["relatedID"] as? String,
                        isRead: data["isRead"] as? Bool ?? false,
                        createdAt: createdAt
                    )
                }
                self.unreadCount = self.items.filter { !$0.isRead }.count
            }
    }

    func stopListener() {
        listener?.remove()
        listener = nil
    }

    func markAsRead(_ item: ActivityItem) {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        Task {
            try? await db.collection("users").document(uid)
                .collection("activity").document(item.id)
                .updateData(["isRead": true])
        }
    }

    func markAllAsRead() {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        let unread = items.filter { !$0.isRead }
        Task {
            for item in unread {
                try? await db.collection("users").document(uid)
                    .collection("activity").document(item.id)
                    .updateData(["isRead": true])
            }
        }
    }
}
