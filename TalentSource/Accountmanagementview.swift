// AccountManagementView.swift
// TalentSource

import SwiftUI

// MARK: - Account Management View

struct AccountManagementView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showFreezeSheet  = false
    @State private var showDeleteSheet  = false

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {

                        // ── Başlık ───────────────────────────
                        VStack(spacing: TSTheme.Spacing.sm) {
                            Image(systemName: "person.badge.shield.checkmark.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(TSTheme.accentGradient)
                                .padding(.top, TSTheme.Spacing.xl)

                            Text(lz("account_management"))
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(TSTheme.textPrimary)

                            Text(lz("account_mgmt_desc"))
                                .font(TSTheme.Font.body)
                                .foregroundColor(TSTheme.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        // ── Hesabı Dondur ─────────────────────
                        actionCard(
                            icon: "snowflake",
                            iconColor: Color.blue,
                            title: lz("freeze_account"),
                            description: lz("freeze_account_desc"),
                            buttonLabel: lz("freeze_account"),
                            buttonColor: Color.blue
                        ) {
                            showFreezeSheet = true
                        }

                        // ── Hesabı Sil ────────────────────────
                        actionCard(
                            icon: "trash.fill",
                            iconColor: Color.red,
                            title: lz("delete_account"),
                            description: lz("delete_account_desc"),
                            buttonLabel: lz("delete_account"),
                            buttonColor: Color.red
                        ) {
                            showDeleteSheet = true
                        }

                        Spacer().frame(height: 40)
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
        .sheet(isPresented: $showFreezeSheet) {
            FreezeAccountSheet()
                .environmentObject(authVM)
        }
        .sheet(isPresented: $showDeleteSheet) {
            DeleteAccountSheet()
                .environmentObject(authVM)
        }
    }

    @ViewBuilder
    private func actionCard(
        icon: String,
        iconColor: Color,
        title: String,
        description: String,
        buttonLabel: String,
        buttonColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.lg) {
            HStack(spacing: TSTheme.Spacing.md) {
                ZStack {
                    Circle()
                        .fill(iconColor.opacity(0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundColor(iconColor)
                }
                Text(title)
                    .font(TSTheme.Font.headline)
                    .foregroundColor(TSTheme.textPrimary)
            }

            Text(description)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                action()
            } label: {
                Text(buttonLabel)
                    .font(TSTheme.Font.body.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(buttonColor)
                    .cornerRadius(TSTheme.Radius.md)
            }
        }
        .padding(TSTheme.Spacing.xl)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(
            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(TSTheme.border, lineWidth: 0.5)
        )
    }
}

// MARK: - Freeze Account Sheet (2 Aşamalı)

struct FreezeAccountSheet: View {
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    // Aşama 1: Onay  |  Aşama 2: Şifre Doğrulama
    @State private var step: Int = 1
    @State private var password: String = ""
    @State private var isLoading = false
    @State private var errorText: String = ""

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: TSTheme.Spacing.xxl) {
                    stepIndicator(current: step, total: 2)

                    if step == 1 {
                        // ── Aşama 1: Bilgilendirme ve onay ──
                        VStack(spacing: TSTheme.Spacing.lg) {
                            Image(systemName: "snowflake")
                                .font(.system(size: 52))
                                .foregroundColor(.blue)

                            VStack(spacing: TSTheme.Spacing.sm) {
                                Text(lz("freeze_account"))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(TSTheme.textPrimary)

                                Text(lz("freeze_what_happens"))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textSecondary)
                            }

                            VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                                infoRow(icon: "eye.slash.fill",  color: .blue, text: lz("freeze_bullet_1"))
                                infoRow(icon: "magnifyingglass.circle.fill", color: .blue, text: lz("freeze_bullet_2"))
                                infoRow(icon: "message.badge.fill", color: .blue, text: lz("freeze_no_messages"))
                                infoRow(icon: "checkmark.shield.fill", color: .green, text: lz("freeze_bullet_3"))
                                infoRow(icon: "arrow.counterclockwise.circle.fill", color: .green, text: lz("freeze_bullet_4"))
                            }
                            .padding(TSTheme.Spacing.lg)
                            .background(TSTheme.surfacePrimary)
                            .cornerRadius(TSTheme.Radius.lg)
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)

                        Spacer()

                        VStack(spacing: TSTheme.Spacing.md) {
                            Button {
                                withAnimation { step = 2 }
                            } label: {
                                Text(lz("continue_btn"))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(GlowButtonStyle())

                            Button { dismiss() } label: {
                                Text(lz("cancel"))
                                    .foregroundColor(TSTheme.textSecondary)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)
                        .padding(.bottom, 32)

                    } else {
                        // ── Aşama 2: Şifre doğrulama ──
                        VStack(spacing: TSTheme.Spacing.lg) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 48))
                                .foregroundColor(.blue)

                            VStack(spacing: TSTheme.Spacing.sm) {
                                Text(lz("verify_identity"))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(TSTheme.textPrimary)
                                Text(lz("enter_password_freeze"))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                            }

                            TalentSourceSecureField(
                                icon: "lock.fill",
                                placeholder: lz("password"),
                                text: $password
                            )
                            .padding(.horizontal, TSTheme.Spacing.xl)

                            if !errorText.isEmpty {
                                Text(errorText)
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(.red)
                                    .padding(.horizontal, TSTheme.Spacing.xl)
                            }
                        }

                        Spacer()

                        VStack(spacing: TSTheme.Spacing.md) {
                            Button {
                                Task { await freezeAccount() }
                            } label: {
                                HStack {
                                    if isLoading { ProgressView().tint(.white) }
                                    else {
                                        Image(systemName: "snowflake")
                                        Text(lz("freeze_account"))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(password.isEmpty ? Color.blue.opacity(0.4) : Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(TSTheme.Radius.md)
                            }
                            .disabled(password.isEmpty || isLoading)

                            Button { withAnimation { step = 1 } } label: {
                                Text(lz("back"))
                                    .foregroundColor(TSTheme.textSecondary)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)
                        .padding(.bottom, 32)
                    }
                }
                .padding(.top, TSTheme.Spacing.xl)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func freezeAccount() async {
        isLoading = true
        errorText = ""

        let success = await authVM.freezeAccount(password: password)

        if success {
            dismiss()
        } else {
            errorText = lz("wrong_password")
        }
        isLoading = false
    }
}

// MARK: - Delete Account Sheet (2 Aşamalı)

struct DeleteAccountSheet: View {
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var step: Int = 1
    @State private var password: String = ""
    @State private var confirmText: String = ""
    @State private var isLoading = false
    @State private var errorText: String = ""

    private let deleteConfirmWord = lz("delete_confirm_word")

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: TSTheme.Spacing.xxl) {
                    stepIndicator(current: step, total: 2)

                    if step == 1 {
                        // ── Aşama 1: Uyarı ──
                        VStack(spacing: TSTheme.Spacing.lg) {
                            Image(systemName: "trash.circle.fill")
                                .font(.system(size: 52))
                                .foregroundColor(.red)

                            VStack(spacing: TSTheme.Spacing.sm) {
                                Text(lz("delete_account"))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(TSTheme.textPrimary)
                                Text(lz("cannot_undo"))
                                    .font(TSTheme.Font.body.weight(.semibold))
                                    .foregroundColor(.red)
                            }

                            VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                                infoRow(icon: "person.fill.xmark", color: .red, text: lz("delete_bullet_1"))
                                infoRow(icon: "photo.fill.on.rectangle.fill", color: .red, text: lz("delete_bullet_2"))
                                infoRow(icon: "message.fill", color: .red, text: lz("delete_bullet_3"))
                                infoRow(icon: "star.slash.fill", color: .red, text: lz("delete_bullet_4"))
                                infoRow(icon: "creditcard.fill", color: .orange, text: "Aktif aboneliğin iptal edilir")
                                infoRow(icon: "arrow.uturn.backward.slash", color: .red, text: lz("cannot_undo"))
                            }
                            .padding(TSTheme.Spacing.lg)
                            .background(Color.red.opacity(0.05))
                            .cornerRadius(TSTheme.Radius.lg)
                            .overlay(
                                RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                    .stroke(Color.red.opacity(0.3), lineWidth: 1)
                            )
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)

                        Spacer()

                        VStack(spacing: TSTheme.Spacing.md) {
                            Button {
                                withAnimation { step = 2 }
                            } label: {
                                Text(lz("still_continue"))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color.red)
                                    .foregroundColor(.white)
                                    .cornerRadius(TSTheme.Radius.md)
                            }
                            Button { dismiss() } label: {
                                Text(lz("cancel_keep"))
                                    .foregroundColor(TSTheme.accent)
                                    .fontWeight(.semibold)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)
                        .padding(.bottom, 32)

                    } else {
                        // ── Aşama 2: Şifre + onay kelimesi ──
                        VStack(spacing: TSTheme.Spacing.lg) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 44))
                                .foregroundColor(.red)

                            VStack(spacing: TSTheme.Spacing.sm) {
                                Text(lz("final_confirm"))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(TSTheme.textPrimary)
                                Text(String(format: lz("delete_confirm_prompt"), deleteConfirmWord))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                            }

                            VStack(spacing: TSTheme.Spacing.md) {
                                TalentSourceSecureField(
                                    icon: "lock.fill",
                                    placeholder: lz("password"),
                                    text: $password
                                )

                                // Onay kelimesi girişi
                                HStack(spacing: TSTheme.Spacing.md) {
                                    Image(systemName: "text.cursor")
                                        .foregroundColor(TSTheme.textTertiary)
                                        .frame(width: 20)
                                    TextField(
                                        "",
                                        text: $confirmText,
                                        prompt: Text("\"\(deleteConfirmWord)\" yaz").foregroundColor(TSTheme.textTertiary)
                                    )
                                    .foregroundColor(confirmText == deleteConfirmWord ? .red : TSTheme.textPrimary)
                                    .autocapitalization(.allCharacters)
                                    .disableAutocorrection(true)
                                }
                                .padding(TSTheme.Spacing.lg)
                                .background(TSTheme.surfacePrimary)
                                .cornerRadius(TSTheme.Radius.md)
                                .overlay(
                                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                        .stroke(
                                            confirmText == deleteConfirmWord ? Color.red : TSTheme.border,
                                            lineWidth: confirmText == deleteConfirmWord ? 1.5 : 0.5
                                        )
                                )
                            }
                            .padding(.horizontal, TSTheme.Spacing.xl)

                            if !errorText.isEmpty {
                                Text(errorText)
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(.red)
                                    .padding(.horizontal, TSTheme.Spacing.xl)
                            }
                        }

                        Spacer()

                        let canDelete = !password.isEmpty && confirmText == deleteConfirmWord

                        VStack(spacing: TSTheme.Spacing.md) {
                            Button {
                                Task { await deleteAccount() }
                            } label: {
                                HStack {
                                    if isLoading { ProgressView().tint(.white) }
                                    else {
                                        Image(systemName: "trash.fill")
                                        Text(lz("delete_confirm_btn"))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(canDelete ? Color.red : Color.red.opacity(0.3))
                                .foregroundColor(.white)
                                .cornerRadius(TSTheme.Radius.md)
                            }
                            .disabled(!canDelete || isLoading)

                            Button { withAnimation { step = 1 } } label: {
                                Text(lz("back"))
                                    .foregroundColor(TSTheme.textSecondary)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)
                        .padding(.bottom, 32)
                    }
                }
                .padding(.top, TSTheme.Spacing.xl)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func deleteAccount() async {
        isLoading = true
        errorText = ""

        let success = await authVM.deleteAccount(password: password)

        if !success {
            errorText = lz("wrong_password")
        }
        // Başarılıysa authVM.signOut() çağrılır, view otomatik kapanır
        isLoading = false
    }
}

// MARK: - Frozen Account View

struct FrozenAccountView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @State private var isLoading = false

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()

            VStack(spacing: TSTheme.Spacing.xxl) {
                Spacer()

                VStack(spacing: TSTheme.Spacing.lg) {
                    Image(systemName: "snowflake")
                        .font(.system(size: 64))
                        .foregroundColor(.blue)
                        .symbolEffect(.variableColor)

                    VStack(spacing: TSTheme.Spacing.sm) {
                        Text(lz("account_frozen"))
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(TSTheme.textPrimary)

                        Text(lz("account_frozen_desc"))
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }

                Spacer()

                VStack(spacing: TSTheme.Spacing.md) {
                    Button {
                        Task {
                            isLoading = true
                            await authVM.unfreezeAccount()
                            isLoading = false
                        }
                    } label: {
                        HStack {
                            if isLoading { ProgressView().tint(.white) }
                            else {
                                Image(systemName: "arrow.counterclockwise.circle.fill")
                                Text(lz("reactivate"))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .padding(.horizontal, TSTheme.Spacing.xl)

                    Button {
                        authVM.signOut()
                    } label: {
                        Text(lz("sign_out"))
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
                .padding(.bottom, 48)
            }
        }
    }
}

// MARK: - Shared Helpers

private func stepIndicator(current: Int, total: Int) -> some View {
    HStack(spacing: 8) {
        ForEach(1...total, id: \.self) { i in
            Capsule()
                .fill(i <= current ? TSTheme.accent : TSTheme.border)
                .frame(width: i == current ? 24 : 8, height: 8)
                .animation(.easeInOut(duration: 0.3), value: current)
        }
    }
}

private func infoRow(icon: String, color: Color, text: String) -> some View {
    HStack(spacing: TSTheme.Spacing.md) {
        Image(systemName: icon)
            .font(.system(size: 16))
            .foregroundColor(color)
            .frame(width: 22)
        Text(text)
            .font(TSTheme.Font.body)
            .foregroundColor(TSTheme.textSecondary)
        Spacer()
    }
}
