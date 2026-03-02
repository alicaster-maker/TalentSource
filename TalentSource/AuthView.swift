// AuthView.swift
// TalentSource

import SwiftUI

struct AuthView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @State private var rememberMe = true
    @State private var animateBackground = false
    @State private var showLanguageSheet = false
    @State private var customLanguage: String = ""
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
            Circle()
                .fill(TSTheme.accent.opacity(0.08))
                .frame(width: 400, height: 400)
                .blur(radius: 100)
                .offset(x: animateBackground ? 50 : -50, y: -200)
                .animation(.easeInOut(duration: 6).repeatForever(autoreverses: true), value: animateBackground)

            Group {
                switch authVM.flowState {
                case .signIn:
                    signInView
                case .signUp:
                    signUpView
                case .verifyEmail:
                    EmailVerificationView()
                        .environmentObject(authVM)
                case .resetPassword:
                    resetPasswordView
                case .resetEmailSent:
                    resetEmailSentView
                }
            }
            .transition(.opacity.combined(with: .move(edge: .trailing)))
            .animation(.easeInOut(duration: 0.3), value: authVM.flowState)
        }
        .onAppear { animateBackground = true }
        .alert("Hata", isPresented: $authVM.showError) {
            Button(lz("ok"), role: .cancel) {}
        } message: { Text(authVM.errorMessage) }
        .alert("✓", isPresented: $authVM.showSuccess) {
            Button(lz("ok"), role: .cancel) {}
        } message: { Text(authVM.successMessage) }
        .sheet(isPresented: $showLanguageSheet) {
            LanguagePickerSheet(
                selected: Binding(
                    get: { settings.language },
                    set: { settings.language = $0 }
                ),
                customLanguage: $customLanguage,
                onSelect: { showLanguageSheet = false }
            )
        }
    }

    // MARK: - Sign In View

    private var signInView: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xxl) {
                languageBar
                logoSection

                VStack(spacing: TSTheme.Spacing.lg) {
                    TalentSourceTextField(
                        icon: "envelope.fill",
                        placeholder: lz("email"),
                        text: $authVM.email,
                        keyboardType: .emailAddress
                    )

                    TalentSourceSecureField(
                        icon: "lock.fill",
                        placeholder: lz("password"),
                        text: $authVM.password
                    )

                    // Remember Me + Şifremi Unuttum
                    HStack {
                        Button { rememberMe.toggle() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: rememberMe ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(rememberMe ? TSTheme.accent : TSTheme.textTertiary)
                                    .font(.system(size: 18))
                                Text(lz("remember_me"))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textSecondary)
                            }
                        }
                        Spacer()
                        Button {
                            withAnimation { authVM.flowState = .resetPassword }
                        } label: {
                            Text(lz("forgot_password"))
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.accent)
                        }
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                // Lockout uyarısı
                if authVM.isLockedOut {
                    lockoutBanner
                }

                VStack(spacing: TSTheme.Spacing.md) {
                    Button {
                        Task {
                            await authVM.signIn()
                        }
                    } label: {
                        HStack {
                            if authVM.isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Text(lz("sign_in"))
                                Image(systemName: "arrow.right")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(authVM.isLoading || authVM.isLockedOut)
                    .padding(.horizontal, TSTheme.Spacing.xl)

                    Button {
                        withAnimation(.easeInOut) { authVM.flowState = .signUp }
                    } label: {
                        Text(lz("no_account"))
                            .font(TSTheme.Font.callout)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }

                #if DEBUG
                demoSection
                #endif
                Spacer().frame(height: 40)
            }
        }
    }

    // MARK: - Sign Up View

    private var signUpView: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xxl) {
                languageBar
                logoSection

                VStack(spacing: TSTheme.Spacing.lg) {
                    TalentSourceTextField(
                        icon: "envelope.fill",
                        placeholder: lz("email"),
                        text: $authVM.email,
                        keyboardType: .emailAddress
                    )

                    TalentSourceSecureField(
                        icon: "lock.fill",
                        placeholder: lz("password"),
                        text: $authVM.password
                    )

                    // Şifre güç göstergesi
                    if !authVM.password.isEmpty {
                        PasswordStrengthBar(strength: authVM.passwordStrength)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    TalentSourceSecureField(
                        icon: "lock.rotation",
                        placeholder: lz("confirm_password"),
                        text: $authVM.confirmPassword
                    )

                    // Şifre eşleşme uyarısı
                    if !authVM.confirmPassword.isEmpty && !authVM.doPasswordsMatch {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.red)
                            Text(lz("passwords_no_match"))
                                .font(TSTheme.Font.caption)
                                .foregroundColor(.red)
                            Spacer()
                        }
                        .padding(.horizontal, TSTheme.Spacing.sm)
                        .transition(.opacity)
                    }

                    // Şifre gereksinimleri
                    PasswordRequirementsView(password: authVM.password)
                }
                .padding(.horizontal, TSTheme.Spacing.xl)
                .animation(.easeInOut(duration: 0.2), value: authVM.password)
                .animation(.easeInOut(duration: 0.2), value: authVM.confirmPassword)

                VStack(spacing: TSTheme.Spacing.md) {
                    Button {
                        Task { await authVM.signUp() }
                    } label: {
                        HStack {
                            if authVM.isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Text(lz("create_account"))
                                Image(systemName: "arrow.right")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(authVM.isLoading)
                    .padding(.horizontal, TSTheme.Spacing.xl)

                    Button {
                        withAnimation(.easeInOut) { authVM.flowState = .signIn }
                    } label: {
                        Text(lz("have_account"))
                            .font(TSTheme.Font.callout)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }

                #if DEBUG
                demoSection
                #endif
                Spacer().frame(height: 40)
            }
        }
    }

    // MARK: - Reset Password View

    private var resetPasswordView: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xxl) {
                languageBar

                VStack(spacing: TSTheme.Spacing.md) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(TSTheme.accentGradient)
                    Text(lz("reset_link_title"))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(TSTheme.textPrimary)
                    Text(lz("reset_link_desc"))
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, TSTheme.Spacing.xl)
                }
                .padding(.top, TSTheme.Spacing.xxl)

                VStack(spacing: TSTheme.Spacing.lg) {
                    TalentSourceTextField(
                        icon: "envelope.fill",
                        placeholder: lz("email"),
                        text: $authVM.email,
                        keyboardType: .emailAddress
                    )
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                VStack(spacing: TSTheme.Spacing.md) {
                    Button {
                        Task { await authVM.requestPasswordReset() }
                    } label: {
                        HStack {
                            if authVM.isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Text(lz("send_reset_link"))
                                Image(systemName: "paperplane.fill")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(authVM.isLoading || !authVM.isEmailValid)
                    .padding(.horizontal, TSTheme.Spacing.xl)

                    Button {
                        withAnimation { authVM.flowState = .signIn }
                    } label: {
                        Text(lz("back_to_login"))
                            .font(TSTheme.Font.callout)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
    }

    // MARK: - Reset Email Sent View

    private var resetEmailSentView: some View {
        VStack(spacing: TSTheme.Spacing.xxl) {
            Spacer()

            VStack(spacing: TSTheme.Spacing.lg) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.green)

                Text(lz("reset_email_sent"))
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(TSTheme.textPrimary)

                Text(String(format: lz("reset_email_desc"), authVM.email))
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, TSTheme.Spacing.xxl)
            }

            Spacer()

            Button {
                withAnimation { authVM.flowState = .signIn }
            } label: {
                Text(lz("sign_in"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlowButtonStyle())
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Shared Components

    private var logoSection: some View {
        VStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: "film.stack.fill")
                .font(.system(size: 48))
                .foregroundStyle(TSTheme.accentGradient)
            HStack(spacing: 0) {
                Text("Talent")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(TSTheme.textPrimary)
                Text(" Source")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(TSTheme.accentGradient)
            }
            Text(lz("app_tagline"))
                .font(TSTheme.Font.callout)
                .foregroundColor(TSTheme.textSecondary)
        }
    }

    private var languageBar: some View {
        HStack {
            Spacer()
            Button { showLanguageSheet = true } label: {
                HStack(spacing: 4) {
                    Text(settings.language.flag).font(.system(size: 14))
                    Text(settings.language.displayName)
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                    Image(systemName: "chevron.down").font(.system(size: 10)).foregroundColor(TSTheme.textTertiary)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.full)
            }
        }
        .padding(.horizontal, TSTheme.Spacing.xl)
        .padding(.top, TSTheme.Spacing.lg)
    }

    private var demoSection: some View {
        VStack(spacing: TSTheme.Spacing.md) {
            HStack {
                Rectangle().fill(TSTheme.divider).frame(height: 0.5)
                Text(lz("quick_demo")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                Rectangle().fill(TSTheme.divider).frame(height: 0.5)
            }
            .padding(.horizontal, TSTheme.Spacing.xxl)

            HStack(spacing: TSTheme.Spacing.md) {
                Button { authVM.demoLogin(as: .talent, rememberMe: rememberMe) } label: {
                    Label("Talent Demo", systemImage: "star.fill").frame(maxWidth: .infinity)
                }.buttonStyle(SecondaryButtonStyle())

                Button { authVM.demoLogin(as: .producer, rememberMe: rememberMe) } label: {
                    Label("Producer Demo", systemImage: "film.fill").frame(maxWidth: .infinity)
                }.buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
        }
    }

    private var lockoutBanner: some View {
        HStack(spacing: TSTheme.Spacing.sm) {
            Image(systemName: "lock.shield.fill").foregroundColor(.red)
            Text(String(format: lz("lockout_banner"), authVM.lockoutSecondsRemaining))
                .font(TSTheme.Font.caption)
                .foregroundColor(.red)
        }
        .padding(TSTheme.Spacing.md)
        .background(Color.red.opacity(0.1))
        .cornerRadius(TSTheme.Radius.md)
        .padding(.horizontal, TSTheme.Spacing.xl)
    }
}

// MARK: - Email Verification View

struct EmailVerificationView: View {
    @EnvironmentObject var authVM: AuthViewModel

    @State private var resendCooldown: Int = 0
    @State private var cooldownTimer: Task<Void, Never>? = nil
    @State private var isChecking = false

    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xxl) {
                Spacer().frame(height: TSTheme.Spacing.xxl)

                // İkon + Başlık
                VStack(spacing: TSTheme.Spacing.lg) {
                    ZStack {
                        Circle()
                            .fill(TSTheme.accent.opacity(0.12))
                            .frame(width: 100, height: 100)
                        Image(systemName: "envelope.badge.shield.half.filled.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(TSTheme.accentGradient)
                    }

                    VStack(spacing: TSTheme.Spacing.sm) {
                        Text(lz("verify_email_title"))
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(TSTheme.textPrimary)

                        Text(String(format: lz("verify_email_desc"), authVM.email))
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, TSTheme.Spacing.xl)
                    }
                }

                // Adım açıklaması
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    instructionRow("1", text: lz("verify_step_1"))
                    instructionRow("2", text: lz("verify_step_2"))
                    instructionRow("3", text: lz("verify_step_3"))
                }
                .padding(TSTheme.Spacing.lg)
                .background(TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.lg)
                .padding(.horizontal, TSTheme.Spacing.xl)

                // Doğrulandı butonu
                VStack(spacing: TSTheme.Spacing.md) {
                    Button {
                        Task { await authVM.checkEmailVerification() }
                    } label: {
                        HStack {
                            if authVM.isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Text(lz("ive_verified"))
                                Image(systemName: "checkmark.shield.fill")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(authVM.isLoading)
                    .padding(.horizontal, TSTheme.Spacing.xl)

                    // Yeniden gönder
                    VStack(spacing: TSTheme.Spacing.sm) {
                        Text(lz("didnt_get_code"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)

                        Button {
                            Task {
                                await authVM.resendVerificationEmail()
                                startCooldown()
                            }
                        } label: {
                            if resendCooldown > 0 {
                                Text(String(format: lz("resend_cooldown"), resendCooldown))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textTertiary)
                            } else {
                                Text(lz("resend_code"))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.accent)
                            }
                        }
                        .disabled(resendCooldown > 0 || authVM.isLoading)
                    }
                }

                // Geri dön
                Button {
                    withAnimation { authVM.flowState = .signUp }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left")
                        Text(lz("back"))
                    }
                    .font(TSTheme.Font.callout)
                    .foregroundColor(TSTheme.textSecondary)
                }

                Spacer().frame(height: 40)
            }
        }
        .onAppear { startCooldown() }
    }

    @ViewBuilder
    private func instructionRow(_ number: String, text: String) -> some View {
        HStack(spacing: TSTheme.Spacing.md) {
            ZStack {
                Circle()
                    .fill(TSTheme.accent.opacity(0.15))
                    .frame(width: 28, height: 28)
                Text(number)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(TSTheme.accent)
            }
            Text(text)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
            Spacer()
        }
    }

    private func startCooldown() {
        cooldownTimer?.cancel()
        resendCooldown = 60
        cooldownTimer = Task {
            while resendCooldown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                resendCooldown -= 1
            }
        }
    }
}

// MARK: - OTP Input View (6 kutucuk)

struct OTPInputView: View {
    @Binding var code: String

    private let digitCount = 6

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<digitCount, id: \.self) { index in
                digitBox(index: index)
            }
        }
        .padding(.horizontal, TSTheme.Spacing.xl)
        .overlay(
            // Gizli TextField — tüm input buradan alınır
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .foregroundColor(.clear)
                .accentColor(.clear)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: code) { newVal in
                    code = String(newVal.filter { $0.isNumber }.prefix(digitCount))
                }
        )
    }

    @ViewBuilder
    private func digitBox(index: Int) -> some View {
        let digit: String = {
            guard index < code.count else { return "" }
            let i = code.index(code.startIndex, offsetBy: index)
            return String(code[i])
        }()

        let isFilled = index < code.count

        ZStack {
            RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                .fill(TSTheme.surfacePrimary)
                .overlay(
                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                        .stroke(isFilled ? TSTheme.accent : TSTheme.border,
                                lineWidth: isFilled ? 1.5 : 0.5)
                )
                .frame(height: 56)

            Text(digit)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(TSTheme.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.1), value: isFilled)
    }
}

// MARK: - Password Strength Bar

struct PasswordStrengthBar: View {
    let strength: PasswordStrength

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Çubuk
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(TSTheme.border)
                        .frame(height: 4)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(strength.color)
                        .frame(width: geo.size.width * CGFloat(strength.rawValue) / 4.0, height: 4)
                        .animation(.easeInOut(duration: 0.3), value: strength.rawValue)
                }
            }
            .frame(height: 4)

            // Etiket
            HStack {
                Text(String(format: lz("password_strength"), strength.label))
                    .font(TSTheme.Font.caption)
                    .foregroundColor(strength.color)
                Spacer()
            }
        }
        .padding(.horizontal, TSTheme.Spacing.sm)
    }
}

// MARK: - Password Requirements View

struct PasswordRequirementsView: View {
    let password: String

    private var hasLength: Bool { password.count >= 8 }
    private var hasUppercase: Bool { password.range(of: "[A-Z]", options: .regularExpression) != nil }
    private var hasNumber: Bool { password.range(of: "[0-9]", options: .regularExpression) != nil }
    private var hasSpecial: Bool { password.range(of: "[^A-Za-z0-9]", options: .regularExpression) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            requirementRow("En az 8 karakter", met: hasLength)
            requirementRow(lz("pw_req_upper"), met: hasUppercase)
            requirementRow("En az 1 rakam (0-9)", met: hasNumber)
            requirementRow(lz("pw_req_special"), met: hasSpecial)
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
        .padding(.horizontal, TSTheme.Spacing.sm)
    }

    private func requirementRow(_ text: String, met: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 14))
                .foregroundColor(met ? .green : TSTheme.textTertiary)
            Text(text)
                .font(TSTheme.Font.caption)
                .foregroundColor(met ? TSTheme.textSecondary : TSTheme.textTertiary)
        }
    }
}

// MARK: - TextField / SecureField Components

struct TalentSourceTextField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default

    var body: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: icon).foregroundColor(TSTheme.textTertiary).frame(width: 20)
            TextField("", text: $text, prompt: Text(placeholder).foregroundColor(TSTheme.textTertiary))
                .foregroundColor(TSTheme.textPrimary)
                .keyboardType(keyboardType)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md).stroke(TSTheme.border, lineWidth: 0.5))
    }
}

struct TalentSourceSecureField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    @State private var showPassword = false

    var body: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: icon).foregroundColor(TSTheme.textTertiary).frame(width: 20)
            Group {
                if showPassword {
                    TextField("", text: $text, prompt: Text(placeholder).foregroundColor(TSTheme.textTertiary))
                } else {
                    SecureField("", text: $text, prompt: Text(placeholder).foregroundColor(TSTheme.textTertiary))
                }
            }
            .foregroundColor(TSTheme.textPrimary).autocapitalization(.none)
            Button { showPassword.toggle() } label: {
                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill").foregroundColor(TSTheme.textTertiary)
            }
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md).stroke(TSTheme.border, lineWidth: 0.5))
    }
}

// MARK: - User Type Selection Sheet

struct UserTypeSelectionSheet: View {
    @EnvironmentObject var authVM: AuthViewModel
    let rememberMe: Bool
    let onComplete: () -> Void

    @State private var selectedType: UserType = .talent

    var body: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            Spacer().frame(height: TSTheme.Spacing.md)

            VStack(spacing: TSTheme.Spacing.sm) {
                Text(lz("welcome_iam"))
                    .font(TSTheme.Font.title2)
                    .foregroundColor(TSTheme.textPrimary)
                Text(lz("choose_usage"))
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                Text(lz("wont_ask_again"))
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textTertiary)
            }

            HStack(spacing: TSTheme.Spacing.lg) {
                userTypeCard(.talent)
                userTypeCard(.producer)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)

            Button {
                authVM.completeTypeSelection(selectedType, rememberMe: rememberMe)
                onComplete()
            } label: {
                Text("\(selectedType.displayName) olarak devam et").fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlowButtonStyle())
            .padding(.horizontal, TSTheme.Spacing.xl)

            Spacer()
        }
        .background(TSTheme.background.ignoresSafeArea())
    }

    @ViewBuilder
    private func userTypeCard(_ type: UserType) -> some View {
        let isSelected = selectedType == type
        Button { withAnimation(.easeInOut(duration: 0.15)) { selectedType = type } } label: {
            VStack(spacing: TSTheme.Spacing.md) {
                Image(systemName: type.icon)
                    .font(.system(size: 32))
                    .foregroundColor(isSelected ? TSTheme.accent : TSTheme.textTertiary)
                Text(type.displayName)
                    .font(TSTheme.Font.headline)
                    .foregroundColor(isSelected ? TSTheme.textPrimary : TSTheme.textSecondary)
                Text(type == .talent ? lz("talent_desc") : lz("producer_desc"))
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textTertiary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TSTheme.Spacing.xl)
            .background(isSelected ? TSTheme.accent.opacity(0.12) : TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(isSelected ? TSTheme.accent : TSTheme.border,
                        lineWidth: isSelected ? 1.5 : 0.5))
        }
    }
}
