// ContentModerationService.swift
// TalentSource — iOS tarafı moderasyon servisi
//
// Cloud Function upload sonrası Firestore'a status yazar.
// Bu servis o status'u dinler ve UI'ya yansıtır.
//
// Akış:
//   Upload → Firebase Storage → Cloud Function tetiklenir → Vision SafeSearch
//   → Firestore'a "approved" veya "rejected" yazar → Bu servis dinler → UI güncellenir

import SwiftUI
import FirebaseFirestore
import FirebaseStorage
import FirebaseMessaging

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Moderation Status

enum ModerationStatus: String, Codable {
    case pending    = "pending"    // Cloud Function henüz işlemedi
    case moderating = "moderating" // Cloud Function aktif olarak işliyor
    case approved   = "approved"   // Geçti, yayında
    case rejected   = "rejected"   // Reddedildi, silindi
    case error      = "error"      // Kontrol edilemedi, ihtiyatla izin verildi
    case unknown    = "unknown"
}

enum ModerationReason: String {
    case explicitNudity         = "explicit_nudity"
    case suggestiveContent      = "suggestive_content"
    case graphicViolence        = "graphic_violence"
    case explicitNudityInVideo  = "explicit_nudity_in_video"
    case policyViolation        = "policy_violation"

    var userMessage: String {
        switch self {
        case .explicitNudity, .explicitNudityInVideo:
            return lz("moderation_rejected_nudity")
        case .suggestiveContent:
            return lz("moderation_rejected_suggestive")
        case .graphicViolence:
            return lz("moderation_rejected_violence")
        case .policyViolation:
            return lz("moderation_rejected_policy")
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Upload Result (returned immediately after Storage upload)

enum ModerationUploadResult {
    case pending(downloadURL: String)   // Upload OK, moderasyon devam ediyor
    case rejected(reason: ModerationReason)
    case failed(Error)
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - ContentModerationService

@MainActor
final class ContentModerationService: ObservableObject {
    static let shared = ContentModerationService()

    @Published var selfTapeStatus: ModerationStatus = .unknown
    @Published var profilePhotoStatus: ModerationStatus = .unknown
    @Published var rejectionReason: ModerationReason? = nil
    @Published var showRejectionAlert: Bool = false

    private var listeners: [ListenerRegistration] = []
    private var _db: Firestore?
    private var db: Firestore {
        if _db == nil { _db = Firestore.firestore() }
        return _db!
    }

    private init() {}

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: - Upload to Firebase Storage (with path convention)

    /// Self tape video yükleme
    func uploadSelfTape(
        localURL: URL,
        talentID: String,
        onStatusChange: @escaping (ModerationUploadState) -> Void
    ) {
        let fileName = "\(UUID().uuidString).mov"
        let storagePath = "selftapes/\(talentID)/\(fileName)"
        uploadFile(localURL: localURL, storagePath: storagePath, talentID: talentID,
                   section: "selftapes", onStatusChange: onStatusChange)
    }

    /// Profil fotoğrafı yükleme
    func uploadProfilePhoto(
        localURL: URL,
        talentID: String,
        onStatusChange: @escaping (ModerationUploadState) -> Void
    ) {
        let fileName = "\(UUID().uuidString).jpg"
        let storagePath = "profilephotos/\(talentID)/\(fileName)"
        uploadFile(localURL: localURL, storagePath: storagePath, talentID: talentID,
                   section: "profilephotos", onStatusChange: onStatusChange)
    }

    /// Headshot yükleme
    func uploadHeadshot(
        localURL: URL,
        talentID: String,
        onStatusChange: @escaping (ModerationUploadState) -> Void
    ) {
        let fileName = "\(UUID().uuidString).jpg"
        let storagePath = "headshots/\(talentID)/\(fileName)"
        uploadFile(localURL: localURL, storagePath: storagePath, talentID: talentID,
                   section: "headshots", onStatusChange: onStatusChange)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: - Core upload + moderation listener

    private func uploadFile(
        localURL: URL,
        storagePath: String,
        talentID: String,
        section: String,
        onStatusChange: @escaping (ModerationUploadState) -> Void
    ) {
        let storageRef = Storage.storage().reference().child(storagePath)

        onStatusChange(.uploading(progress: 0))

        let uploadTask = storageRef.putFile(from: localURL, metadata: nil)

        // Upload progress
        uploadTask.observe(.progress) { snapshot in
            let pct = Double(snapshot.progress?.completedUnitCount ?? 0) /
                      Double(snapshot.progress?.totalUnitCount ?? 1)
            onStatusChange(.uploading(progress: pct))
        }

        // Upload success → wait for Cloud Function to moderate
        uploadTask.observe(.success) { [weak self] _ in
            guard let self else { return }
            storageRef.downloadURL { url, error in
                guard let downloadURL = url else {
                    onStatusChange(.failed(error ?? URLError(.badServerResponse)))
                    return
                }

                onStatusChange(.moderating)

                // Listen for Cloud Function to write moderation result to Firestore
                self.listenForModerationResult(
                    talentID: talentID,
                    section: section,
                    downloadURL: downloadURL.absoluteString,
                    onStatusChange: onStatusChange
                )
            }
        }

        // Upload failure
        uploadTask.observe(.failure) { snapshot in
            onStatusChange(.failed(snapshot.error ?? URLError(.networkConnectionLost)))
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: - Firestore listener for moderation result

    private func listenForModerationResult(
        talentID: String,
        section: String,
        downloadURL: String,
        onStatusChange: @escaping (ModerationUploadState) -> Void
    ) {
        // Timeout: if Cloud Function doesn't respond in 30s, assume approved
        var timedOut = false
        let timeout = DispatchWorkItem {
            timedOut = true
            onStatusChange(.approved(downloadURL: downloadURL))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: timeout)

        let docRef = db.collection("talent_profiles").document(talentID)

        let listener = docRef.addSnapshotListener { [weak self] snapshot, error in
            guard !timedOut else { return }
            guard let data = snapshot?.data() else { return }

            // Path in Firestore: moderation.{section}.status
            let moderationData = data["moderation"] as? [String: Any]
            let sectionData    = moderationData?[section] as? [String: Any]
            let statusStr      = sectionData?["status"] as? String ?? "unknown"
            let status         = ModerationStatus(rawValue: statusStr) ?? .unknown

            switch status {
            case .approved:
                timeout.cancel()
                onStatusChange(.approved(downloadURL: downloadURL))

            case .rejected:
                timeout.cancel()
                let reasonStr = sectionData?["reason"] as? String ?? "policy_violation"
                let reason    = ModerationReason(rawValue: reasonStr) ?? .policyViolation
                onStatusChange(.rejected(reason: reason))
                // Show alert to user
                Task { @MainActor in
                    self?.rejectionReason  = reason
                    self?.showRejectionAlert = true
                }

            case .pending, .moderating, .unknown:
                break   // Still processing

            case .error:
                // Cloud Function error — optimistically approve
                timeout.cancel()
                onStatusChange(.approved(downloadURL: downloadURL))
            }
        }

        listeners.append(listener)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: - Start listening to a talent's moderation status

    func startListening(talentID: String) {
        stopListening()

        let listener = db.collection("talent_profiles").document(talentID)
            .addSnapshotListener { [weak self] snapshot, _ in
                guard let data = snapshot?.data() else { return }
                let mod = data["moderation"] as? [String: Any]

                let selfTapeStr = (mod?["selftapes"] as? [String: Any])?["status"] as? String ?? "unknown"
                let photoStr    = (mod?["profilephotos"] as? [String: Any])?["status"] as? String ?? "unknown"

                Task { @MainActor in
                    self?.selfTapeStatus     = ModerationStatus(rawValue: selfTapeStr) ?? .unknown
                    self?.profilePhotoStatus = ModerationStatus(rawValue: photoStr)    ?? .unknown
                }
            }

        listeners.append(listener)
    }

    func stopListening() {
        listeners.forEach { $0.remove() }
        listeners.removeAll()
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: - FCM Token registration (for push notifications)

    func registerFCMToken(talentID: String) {
        // Capture db on the main actor before entering the nonisolated callback
        let db = self.db
        Messaging.messaging().token { token, error in
            guard let token, error == nil else { return }
            Task { @MainActor in
                db.collection("fcm_tokens").document(talentID).setData(["token": token])
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Upload State (drives UI)

enum ModerationUploadState {
    case idle
    case uploading(progress: Double)
    case moderating                       // Upload done, Cloud Function working
    case approved(downloadURL: String)    // All clear
    case rejected(reason: ModerationReason)
    case failed(Error)

    var isLoading: Bool {
        switch self { case .uploading, .moderating: return true; default: return false }
    }

    var progressLabel: String {
        switch self {
        case .idle:                return ""
        case .uploading(let p):    return "Yükleniyor… \(Int(p * 100))%"
        case .moderating:          return "İçerik kontrol ediliyor…"
        case .approved:            return "Onaylandı ✓"
        case .rejected:            return "Reddedildi"
        case .failed:              return "Hata oluştu"
        }
    }
}
