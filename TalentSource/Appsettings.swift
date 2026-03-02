// AppSettings.swift
// TalentSource — App-wide settings, shared theme/language enums, and LanguagePickerSheet

import SwiftUI
import Combine

// MARK: - AppTheme
enum AppTheme: String, CaseIterable, Identifiable {
    case dark = "dark"
    case light = "light"
    case system = "system"
    var id: String { rawValue }
    var displayName: String {
        switch self { case .dark: return "Dark"; case .light: return "Light"; case .system: return "System" }
    }
    var icon: String {
        switch self { case .dark: return "moon.fill"; case .light: return "sun.max.fill"; case .system: return "circle.lefthalf.filled" }
    }
    var colorScheme: ColorScheme? {
        switch self { case .dark: return .dark; case .light: return .light; case .system: return nil }
    }
}

// MARK: - AppLanguage
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "English"
    case spanish = "Español"

    var id: String { rawValue }
    var displayName: String { rawValue }
    var flag: String {
        switch self {
        case .english: return "🇺🇸"
        case .spanish: return "🇪🇸"
        }
    }
    var localeIdentifier: String {
        switch self {
        case .english: return "en"
        case .spanish: return "es"
        }
    }
}


// MARK: - AppSettings
class AppSettings: ObservableObject {
    @Published var theme: AppTheme = .dark {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "appTheme") }
    }
    @Published var language: AppLanguage = .english {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "appLanguage")
            LocalizationManager.shared.currentLanguage = language
            UserDefaults.standard.set([language.localeIdentifier], forKey: "AppleLanguages")
            UserDefaults.standard.synchronize()
        }
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: "appTheme"),
           let t = AppTheme(rawValue: saved) { theme = t }
        if let saved = UserDefaults.standard.string(forKey: "appLanguage"),
           let l = AppLanguage(rawValue: saved) {
            language = l
            LocalizationManager.shared.currentLanguage = l
        }
    }

    var appLocale: Locale {
        switch language {
        case .english: return Locale(identifier: "en")
        case .spanish: return Locale(identifier: "es")
        }
    }
}
// MARK: - LanguagePickerSheet
struct LanguagePickerSheet: View {
    @Binding var selected: AppLanguage
    @Binding var customLanguage: String
    let onSelect: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(AppLanguage.allCases) { lang in
                            Button {
                                selected = lang
                                onSelect()
                                dismiss()
                            } label: {
                                HStack(spacing: TSTheme.Spacing.md) {
                                    Text(lang.flag).font(.title2)
                                    Text(lang.displayName)
                                        .font(TSTheme.Font.body)
                                        .foregroundColor(TSTheme.textPrimary)
                                    Spacer()
                                    if selected == lang {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(TSTheme.accent)
                                            .fontWeight(.semibold)
                                    }
                                }
                                .padding(.horizontal, TSTheme.Spacing.lg)
                                .padding(.vertical, 14)
                                .background(selected == lang ? TSTheme.accent.opacity(0.08) : Color.clear)
                            }
                            Divider().background(TSTheme.border.opacity(0.4))
                                .padding(.leading, TSTheme.Spacing.lg + 40)
                        }
                    }
                }
            }
            .navigationTitle(lz("select_language"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }.foregroundColor(TSTheme.accent).fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(TSTheme.surfaceSecondary)
    }
}
