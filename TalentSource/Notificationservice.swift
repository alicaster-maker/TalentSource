// NotificationService.swift
// TalentSource — Local Push Notifications

import Foundation
import Combine
import UserNotifications
import SwiftUI

// MARK: - Notification Categories
enum TSNotificationType: String {
    case newMessage           = "ts_new_message"
    case newCastingCall       = "ts_new_casting_call"
    case profileViewed        = "ts_profile_viewed"
    case applicationUpdate    = "ts_application_update"
    case castingApplication   = "ts_casting_application"
    case newFollower          = "ts_new_follower"
    case profileSaved         = "ts_profile_saved"
    case shortlisted          = "ts_shortlisted"
    case castingInvite        = "ts_casting_invite"
    case castingPosted        = "ts_casting_posted"
    case applicationAccepted  = "ts_application_accepted"
    case applicationRejected  = "ts_application_rejected"
}

// MARK: - Notification Preferences (per-talent)
class NotificationPreferences: ObservableObject {
    static let shared = NotificationPreferences()

    @Published var messageNotificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(messageNotificationsEnabled, forKey: "notif_messages") }
    }
    @Published var castingCallNotificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(castingCallNotificationsEnabled, forKey: "notif_casting") }
    }
    @Published var profileViewedNotificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(profileViewedNotificationsEnabled, forKey: "notif_profile_viewed") }
    }
    @Published var applicationNotificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(applicationNotificationsEnabled, forKey: "notif_applications") }
    }
    // Genre-specific casting call notifications
    @Published var preferredGenreNotifications: Set<RealityShowGenre> {
        didSet {
            let raw = preferredGenreNotifications.map { $0.rawValue }
            UserDefaults.standard.set(raw, forKey: "notif_genres")
        }
    }
    @Published var notifyAllGenres: Bool {
        didSet { UserDefaults.standard.set(notifyAllGenres, forKey: "notif_all_genres") }
    }

    private init() {
        messageNotificationsEnabled  = UserDefaults.standard.object(forKey: "notif_messages") as? Bool ?? true
        castingCallNotificationsEnabled = UserDefaults.standard.object(forKey: "notif_casting") as? Bool ?? true
        profileViewedNotificationsEnabled = UserDefaults.standard.object(forKey: "notif_profile_viewed") as? Bool ?? true
        applicationNotificationsEnabled = UserDefaults.standard.object(forKey: "notif_applications") as? Bool ?? true
        notifyAllGenres = UserDefaults.standard.object(forKey: "notif_all_genres") as? Bool ?? true

        let saved = UserDefaults.standard.stringArray(forKey: "notif_genres") ?? []
        preferredGenreNotifications = Set(saved.compactMap { RealityShowGenre(rawValue: $0) })
    }
}

// MARK: - Notification Service
@MainActor
final class NotificationService: ObservableObject {
    static let shared = NotificationService()
    @Published var isAuthorized = false

    private init() {
        Task { await checkAuthorization() }
    }

    func requestPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .badge, .sound])
            isAuthorized = granted
        } catch {
            print("❌ [Notifications] Permission denied: \(error)")
        }
    }

    func checkAuthorization() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        isAuthorized = settings.authorizationStatus == .authorized
    }

    // MARK: - Send Notifications

    func sendMessageNotification(from senderName: String, preview: String) {
        guard NotificationPreferences.shared.messageNotificationsEnabled else { return }
        schedule(
            id: "msg_\(UUID().uuidString)",
            title: "New message from \(senderName)",
            body: preview,
            category: .newMessage,
            delay: 0.5
        )
    }

    func sendCastingCallNotification(call: CastingCall, forGenres userGenres: Set<RealityShowGenre>) {
        let prefs = NotificationPreferences.shared
        guard prefs.castingCallNotificationsEnabled else { return }

        let shouldNotify = prefs.notifyAllGenres || prefs.preferredGenreNotifications.contains(call.realityGenre)
        guard shouldNotify else { return }

        schedule(
            id: "cast_\(call.id)",
            title: "New \(call.realityGenre.shortName) casting call",
            body: "\(call.title) — \(call.producerCompany)",
            category: .newCastingCall,
            delay: 1.0
        )
    }

    func sendApplicationNotification(talentName: String, callTitle: String) {
        // In production: send push to producer's device via FCM
        // For now: local notification simulating producer receiving it
        schedule(
            id: "apply_\(UUID().uuidString)",
            title: "New Application",
            body: "\(talentName) applied to \(callTitle)",
            category: .castingApplication,
            delay: 1.5
        )
    }

    func sendProfileViewedNotification(by producerName: String) {
        guard NotificationPreferences.shared.profileViewedNotificationsEnabled else { return }
        schedule(
            id: "view_\(UUID().uuidString)",
            title: "Someone viewed your profile",
            body: "\(producerName) checked out your TalentSource profile",
            category: .profileViewed,
            delay: 1.0
        )
    }

    func sendFollowNotification(fromName: String) {
        schedule(
            id: "follow_\(UUID().uuidString)",
            title: "New Follower",
            body: "\(fromName) started following you",
            category: .newFollower,
            delay: 0.5
        )
    }

    func sendProfileSavedNotification(by producerName: String) {
        schedule(
            id: "saved_\(UUID().uuidString)",
            title: "Profile Saved",
            body: "\(producerName) saved your profile to their favorites",
            category: .profileSaved,
            delay: 1.0
        )
    }

    func sendShortlistedNotification(callTitle: String) {
        guard NotificationPreferences.shared.applicationNotificationsEnabled else { return }
        schedule(
            id: "shortlist_\(UUID().uuidString)",
            title: "You've Been Shortlisted!",
            body: "You were shortlisted for \(callTitle)",
            category: .shortlisted,
            delay: 1.0
        )
    }

    func sendCastingInviteNotification(callTitle: String, producerName: String) {
        guard NotificationPreferences.shared.castingCallNotificationsEnabled else { return }
        schedule(
            id: "invite_\(UUID().uuidString)",
            title: "Casting Invite",
            body: "\(producerName) invited you to \(callTitle)",
            category: .castingInvite,
            delay: 1.0
        )
    }

    func sendCastingPostedNotification(call: CastingCall) {
        guard NotificationPreferences.shared.castingCallNotificationsEnabled else { return }
        schedule(
            id: "posted_\(call.id)",
            title: "New Casting Posted",
            body: "\(call.producerName) posted: \(call.title)",
            category: .castingPosted,
            delay: 1.0
        )
    }

    func sendApplicationStatusNotification(status: String, callTitle: String) {
        guard NotificationPreferences.shared.applicationNotificationsEnabled else { return }
        let title: String
        let body: String
        let category: TSNotificationType

        switch status {
        case "accepted":
            title = "Application Accepted!"
            body = "Your application for \(callTitle) was accepted"
            category = .applicationAccepted
        case "rejected":
            title = "Application Update"
            body = "Your application for \(callTitle) was not selected"
            category = .applicationRejected
        case "viewed":
            title = "Application Viewed"
            body = "A producer viewed your application for \(callTitle)"
            category = .applicationUpdate
        default:
            title = "Application Update"
            body = "Status update for \(callTitle)"
            category = .applicationUpdate
        }

        schedule(
            id: "appstatus_\(UUID().uuidString)",
            title: title,
            body: body,
            category: category,
            delay: 1.0
        )
    }

    // MARK: - Internal

    private func schedule(id: String, title: String, body: String, category: TSNotificationType, delay: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category.rawValue

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(delay, 0.1), repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { err in
            if let err { print("❌ [Notifications] Schedule error: \(err)") }
        }
    }
}
