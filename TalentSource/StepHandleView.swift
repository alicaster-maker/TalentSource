// StepHandleView.swift
// TalentSource — Onboarding step for choosing a unique @handle

import SwiftUI

struct StepHandleView: View {
    @ObservedObject var vm: OnboardingViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {

                // Icon
                Image(systemName: "at")
                    .font(.system(size: 48, weight: .light))
                    .foregroundColor(TSTheme.accent)
                    .padding(.top, TSTheme.Spacing.xl)

                // Description
                Text("Choose a unique handle that producers and other talent can use to find you.")
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, TSTheme.Spacing.xl)

                // Handle Input
                VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                    Text("Handle").sectionHeader()

                    HStack(spacing: 4) {
                        Text("@")
                            .font(TSTheme.Font.title2)
                            .foregroundColor(TSTheme.accent)

                        TextField("username", text: $vm.profile.handle)
                            .font(TSTheme.Font.title2)
                            .foregroundColor(TSTheme.textPrimary)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: vm.profile.handle) { _, newValue in
                                // Sanitize: lowercase, remove spaces
                                let sanitized = newValue.lowercased()
                                    .replacingOccurrences(of: " ", with: "")
                                if sanitized != newValue {
                                    vm.profile.handle = sanitized
                                }
                                vm.checkHandleAvailability()
                            }
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                    .overlay(
                        RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                            .stroke(handleBorderColor, lineWidth: 1.5)
                    )

                    // Status indicator
                    handleStatusRow
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                // Suggestion chips
                if vm.profile.handle.isEmpty {
                    suggestionsSection
                }

                Spacer()
            }
        }
    }

    // MARK: - Handle Status

    @ViewBuilder
    private var handleStatusRow: some View {
        let h = vm.profile.handle.trimmingCharacters(in: .whitespaces)
        if h.isEmpty {
            EmptyView()
        } else if h.count < 3 {
            statusLabel("At least 3 characters required", icon: "info.circle", color: TSTheme.textTertiary)
        } else if vm.isCheckingHandle {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Checking availability...")
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textTertiary)
            }
        } else if !vm.handleAvailable {
            statusLabel("This handle is taken", icon: "xmark.circle.fill", color: TSTheme.danger)
        } else {
            statusLabel("@\(h) is available!", icon: "checkmark.circle.fill", color: TSTheme.success)
        }
    }

    private func statusLabel(_ text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(color)
            Text(text)
                .font(TSTheme.Font.caption)
                .foregroundColor(color)
        }
    }

    private var handleBorderColor: Color {
        let h = vm.profile.handle.trimmingCharacters(in: .whitespaces)
        if h.isEmpty || h.count < 3 { return TSTheme.surfaceTertiary }
        if vm.isCheckingHandle { return TSTheme.accent.opacity(0.4) }
        return vm.handleAvailable ? TSTheme.success : TSTheme.danger
    }

    // MARK: - Suggestions

    private var suggestionsSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Text("Suggestions")
                .font(TSTheme.Font.caption)
                .fontWeight(.semibold)
                .foregroundColor(TSTheme.textTertiary)
                .padding(.horizontal, TSTheme.Spacing.xl)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TSTheme.Spacing.sm) {
                    ForEach(suggestedHandles, id: \.self) { suggestion in
                        Button {
                            vm.profile.handle = suggestion
                            vm.checkHandleAvailability()
                        } label: {
                            Text("@\(suggestion)")
                                .font(TSTheme.Font.callout)
                                .foregroundColor(TSTheme.accent)
                                .padding(.horizontal, TSTheme.Spacing.md)
                                .padding(.vertical, TSTheme.Spacing.sm)
                                .background(TSTheme.accent.opacity(0.1))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.xl)
            }
        }
    }

    private var suggestedHandles: [String] {
        let first = vm.profile.firstName.lowercased().trimmingCharacters(in: .whitespaces)
        let last = vm.profile.lastName.lowercased().trimmingCharacters(in: .whitespaces)
        guard !first.isEmpty else { return [] }
        var suggestions: [String] = []
        if !last.isEmpty {
            suggestions.append("\(first)_\(last)")
            suggestions.append("\(first)\(last.prefix(1))")
            suggestions.append("\(first.prefix(1))\(last)")
        }
        suggestions.append("\(first)_tv")
        return suggestions
    }
}
