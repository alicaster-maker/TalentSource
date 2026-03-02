// FirebaseService.swift
// TalentSource
// Firebase Integration Layer (Auth + Firestore + Storage)

import Foundation
import Combine

// MARK: - Firebase Service
// ⚠️ SETUP: Add Firebase SDK via SPM → https://github.com/firebase/firebase-ios-sdk
// Then uncomment the Firebase imports below.

import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

// MARK: - Auth Errors

enum AuthError: LocalizedError {
    case emailAlreadyInUse
    case accountTypeMismatch(String)
    case invalidCredentials
    case emailNotVerified

    var errorDescription: String? {
        switch self {
        case .emailAlreadyInUse:
            return "This email is already registered. Please sign in."
        case .accountTypeMismatch(let existingType):
            let typeLabel = existingType == "producer" ? "Producer" : "Talent"
            return "This email is registered as a \(typeLabel) account. Please sign in as \(typeLabel)."
        case .invalidCredentials:
            return "Incorrect email or password."
        case .emailNotVerified:
            return "Your email has not been verified yet. Please check your inbox."
        }
    }
}

// MARK: - Firebase Service

@MainActor
final class FirebaseService: ObservableObject {

    static let shared = FirebaseService()

    @Published var currentUserID: String?
    @Published var currentUserType: UserType?
    @Published var roleLocked: Bool = false
    @Published var onboardingComplete: Bool = false
    @Published var isAuthenticated: Bool = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    private init() {}

    // MARK: - Session Restore

    /// Uygulama açılışında Firebase'den mevcut oturumu geri yükle.
    /// Throws on Firestore network failure (caller shows retry UI).
    func restoreSession() async throws {
        guard let user = Auth.auth().currentUser else {
            currentUserID = nil
            currentUserType = nil
            roleLocked = false
            onboardingComplete = false
            isAuthenticated = false
            return
        }

        // Email verification postponed (consistent with signIn)

        currentUserID = user.uid

        // Fetch user doc — throws on network failure
        let userDoc = try await fetchUserDoc(uid: user.uid)
        currentUserType = userDoc.userType
        roleLocked = userDoc.roleLocked
        onboardingComplete = userDoc.onboardingComplete

        isAuthenticated = true

        // Profili Firestore'dan yükle
        Task { await ProfileStore.shared.loadFromFirestore() }

        // Producer profili yükle
        if userDoc.userType == .producer {
            Task { await ProducerStore.shared.loadFromFirestore() }
        }

        print("✅ [Auth] Session restored → \(user.uid) | role=\(userDoc.userType?.rawValue ?? "nil") locked=\(userDoc.roleLocked) onboarded=\(userDoc.onboardingComplete)")
    }

    // MARK: - Account Lookup

    /// userType'ı Firestore'dan getir (async)
    func fetchUserType(uid: String) async -> UserType? {
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("users").document(uid).getDocument(),
              let raw = doc.data()?["userType"] as? String else { return nil }
        return UserType(rawValue: raw)
    }

    /// Save userType + lock role in /users/{uid}
    func saveAccountPublic(email: String, userType: UserType) {
        guard let uid = currentUserID else { return }
        let db = Firestore.firestore()
        currentUserType = userType
        roleLocked = true
        Task {
            try? await db.collection("users").document(uid).setData([
                "userType": userType.rawValue,
                "roleLocked": true,
                "email": email
            ], merge: true)
            print("✅ [Firestore] Role locked → \(uid): \(userType.rawValue)")
        }
    }

    // MARK: - User Doc (Single Source of Truth)

    struct UserDoc {
        let userType: UserType?
        let roleLocked: Bool
        let onboardingComplete: Bool
    }

    /// Fetch /users/{uid} — throws on network failure (caller must handle).
    func fetchUserDoc(uid: String) async throws -> UserDoc {
        let db = Firestore.firestore()
        let doc = try await db.collection("users").document(uid).getDocument()
        guard doc.exists, let data = doc.data() else {
            return UserDoc(userType: nil, roleLocked: false, onboardingComplete: false)
        }
        let typeRaw = data["userType"] as? String
        return UserDoc(
            userType: typeRaw.flatMap(UserType.init),
            // Backwards compat: if userType exists but roleLocked field is missing, treat as locked
            roleLocked: data["roleLocked"] as? Bool ?? (typeRaw != nil),
            onboardingComplete: data["onboardingComplete"] as? Bool ?? false
        )
    }

    /// Mark onboarding as complete in /users/{uid}
    func setOnboardingComplete() async {
        guard let uid = currentUserID else { return }
        let db = Firestore.firestore()
        do {
            try await db.collection("users").document(uid).setData([
                "onboardingComplete": true
            ], merge: true)
            onboardingComplete = true
            print("✅ [Firestore] onboardingComplete set → \(uid)")
        } catch {
            print("⚠️ [Firestore] setOnboardingComplete failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Email / Password Auth

    /// Yeni hesap oluştur
    func signUp(email: String, password: String) async throws {
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await Auth.auth().createUser(withEmail: email, password: password)

            let db = Firestore.firestore()

            // Firestore'a user dökümanı yaz (non-blocking — email gönderimini engellemez)
            // userType burada yazılmıyor — type selection ekranından sonra saveAccountPublic ile yazılacak
            // userType burada yazılmıyor — type selection ekranından sonra saveAccountPublic ile yazılacak
            Task {
                do {
                    try await db.collection("users").document(result.user.uid).setData([
                        "email": email.lowercased(),
                        "emailVerified": false,
                        "createdAt": FieldValue.serverTimestamp()
                    ])
                    print("✅ [Firestore] User doc created → \(result.user.uid)")
                } catch {
                    print("⚠️ [Firestore] User doc write failed: \(error.localizedDescription)")
                }
            }

            // Email doğrulama emaili gönder
            do {
                try await result.user.sendEmailVerification()
                print("📧 [Auth] Verification email sent → \(email)")
            } catch {
                print("❌ [Auth] sendEmailVerification failed: \(error.localizedDescription)")
            }

            currentUserID = result.user.uid
            currentUserType = nil  // Type selection ekranı gösterilecek
            // NOT: isAuthenticated burada true yapılmaz — email doğrulaması bekleniyor

        } catch let err as AuthError {
            throw err
        } catch {
            let code = (error as NSError).code
            if code == AuthErrorCode.emailAlreadyInUse.rawValue {
                throw AuthError.emailAlreadyInUse
            }
            throw error
        }
    }

    /// Giriş yap
    func signIn(email: String, password: String) async throws {
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await Auth.auth().signIn(withEmail: email, password: password)

            // Email verification postponed

            currentUserID = result.user.uid

            // Fetch user doc (single source of truth)
            let userDoc = try await fetchUserDoc(uid: result.user.uid)
            currentUserType = userDoc.userType
            roleLocked = userDoc.roleLocked
            onboardingComplete = userDoc.onboardingComplete

            isAuthenticated = true

            print("✅ [Auth] signIn → \(result.user.uid) | role=\(userDoc.userType?.rawValue ?? "nil") locked=\(userDoc.roleLocked) onboarded=\(userDoc.onboardingComplete)")

            // Profili Firestore'dan yükle
            Task { await ProfileStore.shared.loadFromFirestore() }

            // Producer profili yükle
            if userDoc.userType == .producer {
                Task { await ProducerStore.shared.loadFromFirestore() }
            }

        } catch let err as AuthError {
            throw err
        } catch {
            let code = (error as NSError).code
            if code == AuthErrorCode.wrongPassword.rawValue ||
               code == AuthErrorCode.userNotFound.rawValue ||
               code == AuthErrorCode.invalidCredential.rawValue {
                throw AuthError.invalidCredentials
            }
            throw error
        }
    }

    /// Çıkış yap
    func signOut() {
        try? Auth.auth().signOut()
        currentUserID = nil
        currentUserType = nil
        roleLocked = false
        onboardingComplete = false
        isAuthenticated = false
    }

    // MARK: - Email Verification

    /// Email doğrulandı mı kontrol et (user.reload() → isEmailVerified)
    /// Returns true if verified, false if not yet.
    func checkEmailVerified() async throws -> Bool {
        guard let user = Auth.auth().currentUser else { return false }
        try await user.reload()
        if user.isEmailVerified {
            // Firestore'u da güncelle
            let db = Firestore.firestore()
            try? await db.collection("users").document(user.uid).updateData(["emailVerified": true])
            isAuthenticated = true
            return true
        }
        return false
    }

    /// Doğrulama emailini yeniden gönder
    func resendVerificationEmail() async throws {
        guard let user = Auth.auth().currentUser else { return }
        try await user.sendEmailVerification()
        print("📧 [Auth] Verification email resent → \(user.email ?? "")")
    }

    // MARK: - Password Reset

    /// Şifre sıfırlama maili gönder
    func sendPasswordReset(to email: String) async {
        try? await Auth.auth().sendPasswordReset(withEmail: email)
        print("🔑 [Auth] Password reset email sent → \(email)")
    }

    // MARK: - Firestore

    func saveTalentProfile(_ profile: TalentProfile) async throws {
        guard let uid = currentUserID else {
            throw SaveError.missingUserID
        }

        // ── Safety: reject any local:// placeholder URLs ──────────────────
        try assertNoLocalURLs(in: profile)

        // ── Encode profile ────────────────────────────────────────────────
        let jsonData = try JSONEncoder().encode(profile)
        var dict = (try JSONSerialization.jsonObject(with: jsonData) as? [String: Any]) ?? [:]

        // Convert epoch seconds → Firestore Timestamps for proper Date handling
        for key in ["dateOfBirth", "updatedAt", "createdAt", "selfTapeUploadedAt"] {
            if let epoch = dict[key] as? TimeInterval {
                dict[key] = Timestamp(date: Date(timeIntervalSince1970: epoch))
            }
        }

        let db = Firestore.firestore()
        try await db.collection("talent_profiles").document(uid).setData(dict, merge: true)
        print("✅ [Firestore] Talent profile saved → \(uid)")
    }

    /// Fetch a page of talent profiles.
    /// Returns (profiles, lastDocument). Pass lastDocument back as `after:` for next page.
    func fetchTalentProfiles(
        limit: Int = 30,
        after cursor: DocumentSnapshot? = nil
    ) async throws -> (profiles: [TalentProfile], lastDoc: DocumentSnapshot?) {
        let db = Firestore.firestore()
        var query: Query = db.collection("talent_profiles")
            .order(by: "createdAt", descending: true)
            .limit(to: limit)

        if let cursor { query = query.start(afterDocument: cursor) }

        let snapshot = try await query.getDocuments()

        if snapshot.documents.isEmpty {
            // No real profiles in Firestore yet — show mock data in dev builds only.
            // Remove this fallback once real talent accounts exist in the database.
            #if DEBUG
            return (TalentProfile.mockTalents, nil)
            #else
            return ([], nil)
            #endif
        }

        let profiles: [TalentProfile] = snapshot.documents.compactMap { doc in
            let data = Self.convertTimestamps(doc.data())
            guard let jsonData = try? JSONSerialization.data(withJSONObject: data) else { return nil }
            return try? JSONDecoder().decode(TalentProfile.self, from: jsonData)
        }
        return (profiles, snapshot.documents.last)
    }

    func saveProducerProfile(_ profile: ProducerProfile) async throws {
        guard let uid = currentUserID else {
            throw SaveError.missingUserID
        }

        // ── Safety: reject local:// placeholder URLs ──────────────────────
        if let photoURL = profile.profilePhotoURL, photoURL.hasPrefix("local://") {
            print("⚠️ [FirebaseService] Producer profile has local:// URL — skipping save")
            throw SaveError.containsLocalURL
        }

        // ── Encode + save ─────────────────────────────────────────────────
        let jsonData = try JSONEncoder().encode(profile)
        var dict = (try JSONSerialization.jsonObject(with: jsonData) as? [String: Any]) ?? [:]

        // Convert epoch seconds → Timestamps
        for key in ["createdAt", "updatedAt", "lastActiveAt"] {
            if let epoch = dict[key] as? TimeInterval {
                dict[key] = Timestamp(date: Date(timeIntervalSince1970: epoch))
            }
        }

        let db = Firestore.firestore()
        try await db.collection("producers").document(uid).setData(dict, merge: true)
        print("✅ [Firestore] Producer profile saved → \(uid)")
    }

    /// Herhangi bir talent'ın profilini UID ile çek (producer → applicant görüntüleme)
    func fetchTalentProfile(uid: String) async -> TalentProfile? {
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("talent_profiles").document(uid).getDocument(),
              doc.exists,
              var data = doc.data() else {
            print("⚠️ [Firestore] Talent profile not found: \(uid)")
            return nil
        }
        let converted = Self.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: converted),
              var profile = try? JSONDecoder().decode(TalentProfile.self, from: jsonData) else {
            print("⚠️ [Firestore] Talent profile decode failed: \(uid)")
            return nil
        }
        profile.id = uid
        print("✅ [Firestore] Talent profile loaded: \(uid)")
        return profile
    }

    func fetchProducerProfile() async -> ProducerProfile? {
        guard let uid = currentUserID else {
            print("⚠️ [Firestore] fetchProducerProfile: no currentUserID")
            return nil
        }
        return await fetchProducerProfile(uid: uid)
    }

    /// Fetch any producer's profile by UID (e.g. talent viewing a casting call's producer)
    func fetchProducerProfile(uid: String) async -> ProducerProfile? {
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("producers").document(uid).getDocument(),
              doc.exists,
              let data = doc.data() else {
            print("⚠️ [Firestore] Producer profile not found for uid: \(uid)")
            return nil
        }
        let converted = Self.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: converted),
              var profile = try? JSONDecoder().decode(ProducerProfile.self, from: jsonData) else {
            print("⚠️ [Firestore] Producer profile decode failed for uid: \(uid)")
            return nil
        }
        profile.id = uid
        print("✅ [Firestore] Producer profile loaded → \(uid)")
        return profile
    }

    // MARK: - Handle Uniqueness Check
    func checkHandleAvailable(_ handle: String) async -> Bool {
        let db = Firestore.firestore()
        let trimmed = handle.lowercased().trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        do {
            let snapshot = try await db.collection("talent_profiles")
                .whereField("handle", isEqualTo: trimmed)
                .limit(to: 1)
                .getDocuments()
            // Available if no docs found, or only doc is the current user
            if snapshot.documents.isEmpty { return true }
            if let first = snapshot.documents.first, first.documentID == currentUserID { return true }
            return false
        } catch {
            print("⚠️ [Firestore] Handle check failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Check producer handle uniqueness against `producers` collection
    func checkProducerHandleAvailable(_ handle: String) async -> Bool {
        let db = Firestore.firestore()
        let trimmed = handle.lowercased().trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        do {
            let snapshot = try await db.collection("producers")
                .whereField("handle", isEqualTo: trimmed)
                .limit(to: 1)
                .getDocuments()
            if snapshot.documents.isEmpty { return true }
            if let first = snapshot.documents.first, first.documentID == currentUserID { return true }
            return false
        } catch {
            print("⚠️ [Firestore] Producer handle check failed: \(error.localizedDescription)")
            return false
        }
    }

    func uploadImage(data: Data, path: String) async throws -> String {
        let ref = Storage.storage().reference().child(path)
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        _ = try await ref.putDataAsync(data, metadata: metadata)
        let url = try await ref.downloadURL()
        return url.absoluteString
    }

    func uploadVideo(data: Data, path: String) async throws -> String {
        let ref = Storage.storage().reference().child(path)
        let metadata = StorageMetadata()
        metadata.contentType = "video/mp4"
        _ = try await ref.putDataAsync(data, metadata: metadata)
        let url = try await ref.downloadURL()
        return url.absoluteString
    }

    // MARK: - Account Management

    /// Şifre doğrulama (re-authentication) — hesap dondurma/silme için
    func verifyPassword(email: String, password: String) async -> Bool {
        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        do {
            try await Auth.auth().currentUser?.reauthenticate(with: credential)
            return true
        } catch {
            print("⚠️ [Auth] Reauthentication failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Hesap durumunu Firestore'a yaz
    func setAccountStatus(_ status: AccountStatus, for email: String) async {
        guard let uid = currentUserID else { return }
        try? await Firestore.firestore()
            .collection("users").document(uid)
            .updateData(["status": status.rawValue])
        print("🔒 [Auth] Account status updated → \(uid): \(status.rawValue)")
    }

    /// Hesabı ve tüm verileri kalıcı olarak sil
    func deleteAccount(email: String) async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let db = Firestore.firestore()
        try? await db.collection("users").document(uid).delete()
        try? await db.collection("talent_profiles").document(uid).delete()
        try? await db.collection("producers").document(uid).delete()
        try? await Auth.auth().currentUser?.delete()
        print("🗑 [Auth] Hesap silindi → \(uid)")
    }
}


// MARK: - Timestamp Conversion

extension FirebaseService {
    /// Recursively converts all FIRTimestamp values to epoch seconds for JSONDecoder
    static func convertTimestamps(_ dict: [String: Any]) -> [String: Any] {
        var result = dict
        for (key, value) in result {
            if let ts = value as? Timestamp {
                result[key] = ts.dateValue().timeIntervalSince1970
            } else if let nested = value as? [String: Any] {
                result[key] = convertTimestamps(nested)
            } else if let array = value as? [Any] {
                result[key] = array.map { item -> Any in
                    if let ts = item as? Timestamp { return ts.dateValue().timeIntervalSince1970 }
                    if let d = item as? [String: Any] { return convertTimestamps(d) }
                    return item
                }
            }
        }
        return result
    }
}

// MARK: - Save Helpers + Errors

extension FirebaseService {
    /// Scans a Codable object's JSON for any "local://" placeholder values.
    func assertNoLocalURLs<T: Encodable>(in object: T) throws {
        guard let data = try? JSONEncoder().encode(object),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }

        func scanValue(_ value: Any) -> Bool {
            if let s = value as? String { return s.hasPrefix("local://") }
            if let d = value as? [String: Any] { return d.values.contains(where: scanValue) }
            if let a = value as? [Any] { return a.contains(where: scanValue) }
            return false
        }

        if scanValue(dict) {
            print("⚠️ [FirebaseService] Blocked: Codable object contains local:// URL")
            throw SaveError.containsLocalURL
        }
    }
}

enum SaveError: LocalizedError {
    case containsLocalURL
    case missingUserID

    var errorDescription: String? {
        switch self {
        case .containsLocalURL: return "Profile contains a placeholder URL. Please re-upload images."
        case .missingUserID:    return "No authenticated user ID found."
        }
    }
}
