// AuthViewModel.swift
// TalentSource

import SwiftUI
import Combine
import CryptoKit

// MARK: - Admin Service

@MainActor
final class AdminService: ObservableObject {
    static let shared = AdminService()

    @Published var isAdminSession: Bool = false

    private let adminEmail: String?
    private let adminPasswordHash: String?

    private init() {
        #if DEBUG
        if let url = Bundle.main.url(forResource: "AdminDebug", withExtension: "plist"),
           let dict = NSDictionary(contentsOf: url) as? [String: String] {
            adminEmail = dict["AdminEmail"]?.lowercased()
            adminPasswordHash = dict["AdminPasswordHash"]
        } else {
            adminEmail = nil
            adminPasswordHash = nil
        }
        #else
        adminEmail = nil
        adminPasswordHash = nil
        #endif
    }

    func isAdminEmail(_ email: String) -> Bool {
        guard let adminEmail else { return false }
        return email.lowercased().trimmingCharacters(in: .whitespaces) == adminEmail
    }

    func validateAdmin(email: String, password: String) -> Bool {
        guard let adminPasswordHash else { return false }
        guard isAdminEmail(email) else { return false }
        return sha256(password) == adminPasswordHash
    }

    func activateAdminSession() {
        isAdminSession = true
        PaymentService.shared.grantAdminAccess()
    }

    func deactivateAdminSession() {
        isAdminSession = false
    }

    private func sha256(_ input: String) -> String {
        let data = Data(input.utf8)
        let hash = SHA256.hash(data: data)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Global Sign-Out Notification

extension Notification.Name {
    static let tsSignOut = Notification.Name("TS_SIGNOUT")
}

// MARK: - Account Status

enum AccountStatus: String {
    case active  = "active"
    case frozen  = "frozen"
}

// MARK: - Auth Flow State

enum AuthFlowState {
    case signIn
    case signUp
    case verifyEmail
    case resetPassword
    case resetEmailSent
}

// MARK: - Auth View Model

@MainActor
final class AuthViewModel: ObservableObject {

    // ── Flow State ───────────────────────────────────
    @Published var flowState: AuthFlowState = .signIn

    // ── Form Fields ──────────────────────────────────
    @Published var email: String = ""
    @Published var password: String = ""
    @Published var confirmPassword: String = ""

    // ── App State ────────────────────────────────────
    @Published var isAuthenticated: Bool = false
    @Published var isLoading: Bool = false
    @Published var showError: Bool = false
    @Published var errorMessage: String = ""
    @Published var showSuccess: Bool = false
    @Published var successMessage: String = ""

    @Published var currentUserType: UserType?
    @Published var currentUserID: String? = nil
    @Published var currentUserName: String? = nil
    @Published var hasCompletedOnboarding: Bool = false
    @Published var roleLocked: Bool = false
    @Published var sessionLoadFailed: Bool = false

    // ── Hesap Durumu ─────────────────────────────────
    @Published var accountStatus: AccountStatus = .active

    // ── Brute-force Koruması ─────────────────────────
    @Published var isLockedOut: Bool = false
    @Published var lockoutSecondsRemaining: Int = 0

    private var failedAttempts: Int = 0
    private let maxFailedAttempts = 5
    private let lockoutDuration: TimeInterval = 30
    private var lockoutTimer: Task<Void, Never>?

    private let firebase = FirebaseService.shared
    private let kUserType         = "ts_userType"
    private let kOnboarded        = "ts_onboarded"
    private let kSavedEmail       = "ts_savedEmail"
    private let kAccountStatus    = "ts_account_status"

    init() {
        // Hızlı: UI state'i UserDefaults cache'den geri yükle (splash gösterilirken hazır olsun)
        if let typeRaw = UserDefaults.standard.string(forKey: kUserType),
           let type = UserType(rawValue: typeRaw) {
            currentUserType = type
            hasCompletedOnboarding = UserDefaults.standard.bool(forKey: kOnboarded)
            email = UserDefaults.standard.string(forKey: kSavedEmail) ?? ""
            accountStatus = AccountStatus(rawValue: UserDefaults.standard.string(forKey: kAccountStatus) ?? "") ?? .active
        }
        // Async: Firebase oturumunu doğrula (splash ~2.6s sürdüğü için yetişir)
        Task { await restoreFirebaseSession() }
    }

    /// Firebase Auth'dan mevcut oturumu geri yükle
    @MainActor
    func restoreFirebaseSession() async {
        do {
            try await firebase.restoreSession()
            sessionLoadFailed = false
        } catch {
            // Firestore fetch failed — show retry UI
            sessionLoadFailed = true
            print("❌ [AuthVM] restoreSession failed: \(error.localizedDescription)")
            return
        }

        if firebase.isAuthenticated {
            currentUserID = firebase.currentUserID
            currentUserType = firebase.currentUserType
            roleLocked = firebase.roleLocked
            hasCompletedOnboarding = firebase.onboardingComplete

            currentUserName = ProfileStore.shared.talentProfile.fullName

            if let type = currentUserType {
                UserDefaults.standard.set(type.rawValue, forKey: kUserType)
            }
            persistSession()
            isAuthenticated = true
        } else {
            if isAuthenticated {
                isAuthenticated = false
                currentUserType = nil
                roleLocked = false
                hasCompletedOnboarding = false
                clearUserDefaultsCache()
            }
        }
    }

    /// Retry after a failed session load
    func retrySessionLoad() async {
        sessionLoadFailed = false
        await restoreFirebaseSession()
    }

    // MARK: - Validation

    var isEmailValid: Bool {
        let regex = /^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/
        return email.wholeMatch(of: regex) != nil
    }

    var passwordStrength: PasswordStrength {
        PasswordStrength.evaluate(password)
    }

    var isPasswordValid: Bool {
        passwordStrength.isAcceptable
    }

    var doPasswordsMatch: Bool { password == confirmPassword }
    var canSignUp: Bool { isEmailValid && isPasswordValid && doPasswordsMatch }
    var canSignIn: Bool { isEmailValid && !password.isEmpty && !isLockedOut }

    // MARK: - Sign Up

    func signUp() async {
        guard canSignUp else {
            if !isEmailValid {
                showErrorMessage(lz("enter_valid_email"))
            } else if !isPasswordValid {
                showErrorMessage(passwordStrength.errorDescription)
            } else {
                showErrorMessage(lz("passwords_no_match"))
            }
            return
        }

        if AdminService.shared.isAdminEmail(email) {
            showErrorMessage(lz("email_already_used"))
            return
        }

        isLoading = true

        do {
            try await firebase.signUp(email: email, password: password)
            flowState = .verifyEmail
        } catch {
            showErrorMessage(error.localizedDescription)
        }

        isLoading = false
    }

    // MARK: - Email Verification

    /// Firebase'den email doğrulandı mı kontrol et
    func checkEmailVerification() async {
        // TODO: Production'da gerçek doğrulama kontrolü yap
        // Şimdilik direkt geç
        isLoading = true
        currentUserID = firebase.currentUserID
        isAuthenticated = true
        persistSession()
        showSuccessMessage(lz("email_verified"))
        isLoading = false
    }

    /// Doğrulama emailini yeniden gönder
    func resendVerificationEmail() async {
        isLoading = true
        do {
            try await firebase.resendVerificationEmail()
            showSuccessMessage(lz("code_resent"))
        } catch {
            showErrorMessage(error.localizedDescription)
        }
        isLoading = false
    }

    // MARK: - Sign In

    func signIn() async {
        guard canSignIn else {
            if isLockedOut {
                showErrorMessage(String(format: lz("too_many_attempts"), lockoutSecondsRemaining))
            } else {
                showErrorMessage(lz("enter_email_password"))
            }
            return
        }

        isLoading = true

        if AdminService.shared.validateAdmin(email: email, password: password) {
            isAuthenticated = true
            AdminService.shared.activateAdminSession()
            isLoading = false
            return
        }

        do {
            try await firebase.signIn(email: email, password: password)
            failedAttempts = 0

            currentUserID = firebase.currentUserID
            currentUserType = firebase.currentUserType
            roleLocked = firebase.roleLocked
            hasCompletedOnboarding = firebase.onboardingComplete

            currentUserName = ProfileStore.shared.talentProfile.fullName

            if currentUserType != nil {
                persistSession()
            }
            isAuthenticated = true
        } catch {
            recordFailedAttempt()
            showErrorMessage(error.localizedDescription)
        }

        isLoading = false
    }

    // MARK: - Password Reset

    func requestPasswordReset() async {
        guard isEmailValid else {
            showErrorMessage(lz("enter_valid_email"))
            return
        }

        isLoading = true
        await firebase.sendPasswordReset(to: email)
        flowState = .resetEmailSent
        isLoading = false
    }

    // MARK: - User Type Selection

    func completeTypeSelection(_ type: UserType, rememberMe: Bool) {
        currentUserType = type
        roleLocked = true
        hasCompletedOnboarding = false   // Both talent and producer go through onboarding
        firebase.saveAccountPublic(email: email, userType: type)
        persistSession()
    }

    // MARK: - Demo Login (DEBUG only)

    #if DEBUG
    func demoLogin(as type: UserType, rememberMe: Bool) {
        currentUserType = type
        isAuthenticated = true
        accountStatus = .active
        hasCompletedOnboarding = true   // Skip onboarding for demo accounts
        persistSession()
    }
    #endif

    // MARK: - Hesap Dondurma

    /// Şifreyi doğrular ve hesabı dondurur. Başarıysa true döner.
    func freezeAccount(password: String) async -> Bool {
        let isValid = await firebase.verifyPassword(email: email, password: password)
        guard isValid else { return false }

        accountStatus = .frozen
        UserDefaults.standard.set(AccountStatus.frozen.rawValue, forKey: kAccountStatus)
        await firebase.setAccountStatus(.frozen, for: email)
        signOut()
        return true
    }

    /// Hesabı tekrar aktifleştirir
    func unfreezeAccount() async {
        accountStatus = .active
        UserDefaults.standard.set(AccountStatus.active.rawValue, forKey: kAccountStatus)
        await firebase.setAccountStatus(.active, for: email)
    }

    // MARK: - Hesap Silme

    func deleteAccount(password: String) async -> Bool {
        let isValid = await firebase.verifyPassword(email: email, password: password)
        guard isValid else { return false }
        await firebase.deleteAccount(email: email)
        signOut()
        return true
    }

    // MARK: - Sign Out

    func signOut() {
        // Post global notification so any listener in the app can react
        NotificationCenter.default.post(name: .tsSignOut, object: nil)

        firebase.signOut()
        isAuthenticated = false
        currentUserType = nil
        roleLocked = false
        hasCompletedOnboarding = false
        sessionLoadFailed = false
        email = ""; password = ""; confirmPassword = ""
        flowState = .signIn
        failedAttempts = 0
        lockoutTimer?.cancel()
        isLockedOut = false
        clearUserDefaultsCache()
        ApplicationService.shared.stopListeners()
        MessagingViewModel.shared.stopListeners()
        ProjectService.shared.stopListeners()
        CastingInviteService.shared.stopListeners()
        ProfileStore.shared.update(TalentProfile())
        ProducerStore.shared.resetForSignOut()
        PaymentService.shared.resetForSignOut()
        FollowService.shared.resetForSignOut()
        AnalyticsService.shared.resetForSignOut()
        AdminService.shared.deactivateAdminSession()
    }

    func persistSession() {
        guard let type = currentUserType else { return }
        UserDefaults.standard.set(type.rawValue, forKey: kUserType)
        UserDefaults.standard.set(hasCompletedOnboarding, forKey: kOnboarded)
        UserDefaults.standard.set(email, forKey: kSavedEmail)
    }

    func clearUserDefaultsCache() {
        UserDefaults.standard.removeObject(forKey: kUserType)
        UserDefaults.standard.removeObject(forKey: kOnboarded)
        UserDefaults.standard.removeObject(forKey: kSavedEmail)
        UserDefaults.standard.removeObject(forKey: kAccountStatus)
        UserDefaults.standard.removeObject(forKey: "ts_viewers_unlocked")
        UserDefaults.standard.removeObject(forKey: "ts_talent_profile")
        UserDefaults.standard.removeObject(forKey: "ts_feed_shortlist")
    }

    // MARK: - Private Helpers

    private func recordFailedAttempt() {
        failedAttempts += 1
        if failedAttempts >= maxFailedAttempts {
            startLockout()
        }
    }

    private func startLockout() {
        isLockedOut = true
        lockoutSecondsRemaining = Int(lockoutDuration)
        lockoutTimer?.cancel()
        lockoutTimer = Task {
            while lockoutSecondsRemaining > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                lockoutSecondsRemaining -= 1
            }
            isLockedOut = false
            failedAttempts = 0
        }
    }

    func showErrorMessage(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func showSuccessMessage(_ message: String) {
        successMessage = message
        showSuccess = true
    }
}

// MARK: - Password Strength

enum PasswordStrength: Int, CaseIterable {
    case weak   = 1
    case fair   = 2
    case good   = 3
    case strong = 4

    static func evaluate(_ password: String) -> PasswordStrength {
        var score = 0
        if password.count >= 8  { score += 1 }
        if password.count >= 12 { score += 1 }
        if password.range(of: "[A-Z]", options: .regularExpression) != nil { score += 1 }
        if password.range(of: "[0-9]", options: .regularExpression) != nil { score += 1 }
        if password.range(of: "[^A-Za-z0-9]", options: .regularExpression) != nil { score += 1 }
        switch score {
        case 0...1: return .weak
        case 2:     return .fair
        case 3:     return .good
        default:    return .strong
        }
    }

    var isAcceptable: Bool { self.rawValue >= PasswordStrength.good.rawValue }

    var label: String {
        switch self {
        case .weak:   return lz("strength_weak")
        case .fair:   return "Orta"
        case .good:   return lz("strength_good")
        case .strong: return lz("strength_strong")
        }
    }

    var color: Color {
        switch self {
        case .weak:   return .red
        case .fair:   return .orange
        case .good:   return Color(hex: "E85D04")
        case .strong: return .green
        }
    }

    var errorDescription: String {
        lz("password_requirements")
    }
}
