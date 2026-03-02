// ProducerOnboardingView.swift
// TalentSource
// Producer Onboarding — 3 adımlı kayıt akışı

import SwiftUI
import FirebaseAuth

// MARK: - Steps

enum ProducerOnboardingStep: Int, CaseIterable {
    case basicInfo    = 0
    case professional = 1
    case handle       = 2
    case projects     = 3
}

// MARK: - ViewModel

@MainActor
final class ProducerOnboardingViewModel: ObservableObject {

    @Published var currentStep: ProducerOnboardingStep = .basicInfo

    // Step 1 — Temel Bilgiler
    @Published var firstName: String = ""
    @Published var lastName: String  = ""
    @Published var age: String       = ""
    @Published var country: String   = ""
    @Published var city: String      = ""

    var autoEmail: String { Auth.auth().currentUser?.email ?? "" }

    // Step 2 — Profesyonel
    @Published var title: String   = ""
    @Published var company: String = ""
    @Published var selectedGenres: [RealityShowGenre] = []

    // Step 3 — Handle
    @Published var handle: String = ""
    @Published var isCheckingHandle: Bool = false
    @Published var handleAvailable: Bool = false
    private var handleCheckTask: Task<Void, Never>?

    // Step 4 — Projeler (opsiyonel)
    @Published var activeProjectTitle: String = ""
    @Published var activeProjectRole: String  = ""
    @Published var activeProjectType: ProjectType = .realityShow

    @Published var showErrors: Bool = false
    @Published var errorMessage: String = ""
    @Published var isLoading: Bool = false

    var totalSteps: Int { ProducerOnboardingStep.allCases.count }

    var step1Valid: Bool {
        !firstName.trimmingCharacters(in: .whitespaces).isEmpty &&
        !lastName.trimmingCharacters(in: .whitespaces).isEmpty &&
        !country.trimmingCharacters(in: .whitespaces).isEmpty &&
        Int(age) != nil && Int(age)! > 0
    }

    var step2Valid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func checkHandleAvailability() {
        let h = handle.lowercased().trimmingCharacters(in: .whitespaces)
        guard h.count >= 3 else {
            handleAvailable = false
            return
        }
        handleCheckTask?.cancel()
        isCheckingHandle = true
        handleCheckTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            let available = await FirebaseService.shared.checkProducerHandleAvailable(h)
            guard !Task.isCancelled else { return }
            handleAvailable = available
            isCheckingHandle = false
        }
    }

    func next() {
        switch currentStep {
        case .basicInfo:
            guard step1Valid else {
                showErrors = true
                errorMessage = "Ad, soyad, yaş ve ülke zorunludur."
                return
            }
        case .professional:
            guard step2Valid else {
                showErrors = true
                errorMessage = "Unvan zorunludur (ör. Executive Producer)."
                return
            }
        case .handle:
            // Handle is optional but if typed, must be available
            let h = handle.trimmingCharacters(in: .whitespaces)
            if !h.isEmpty && h.count < 3 {
                showErrors = true
                errorMessage = "Handle must be at least 3 characters."
                return
            }
        case .projects:
            return
        }
        showErrors = false
        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = ProducerOnboardingStep(rawValue: currentStep.rawValue + 1) ?? .projects
        }
    }

    func back() {
        guard currentStep.rawValue > 0 else { return }
        showErrors = false
        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = ProducerOnboardingStep(rawValue: currentStep.rawValue - 1) ?? .basicInfo
        }
    }

    func buildProfile() -> ProducerProfile {
        var profile = ProducerProfile()
        profile.firstName = firstName.trimmingCharacters(in: .whitespaces)
        profile.lastName  = lastName.trimmingCharacters(in: .whitespaces)
        profile.handle    = handle.lowercased().trimmingCharacters(in: .whitespaces)
        profile.age       = Int(age) ?? 0
        profile.email     = autoEmail
        profile.title     = title.trimmingCharacters(in: .whitespaces)
        profile.company   = company.trimmingCharacters(in: .whitespaces)
        profile.location  = [city, country]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        profile.genreSpecialties = selectedGenres

        let atTitle = activeProjectTitle.trimmingCharacters(in: .whitespaces)
        if !atTitle.isEmpty {
            let proj = ProducerProject(
                title: atTitle,
                type: activeProjectType,
                role: activeProjectRole.trimmingCharacters(in: .whitespaces),
                year: Calendar.current.component(.year, from: Date()),
                isActive: true
            )
            profile.activeProjects = [proj]
        }
        return profile
    }

    func save(onComplete: @escaping () -> Void) {
        isLoading = true
        let profile = buildProfile()
        Task {
            do {
                try await FirebaseService.shared.saveProducerProfile(profile)
                print("✅ [ProducerOnboarding] Profile saved")
                onComplete()
            } catch {
                print("⚠️ [ProducerOnboarding] Save failed: \(error.localizedDescription)")
                errorMessage = "Could not save profile: \(error.localizedDescription)"
                showErrors = true
            }
            isLoading = false
        }
    }
}

// MARK: - Container

struct ProducerOnboardingView: View {
    @StateObject private var vm = ProducerOnboardingViewModel()
    let onComplete: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Progress bar
                    progressHeader

                    // Error banner
                    if vm.showErrors {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text(vm.errorMessage)
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.textPrimary)
                            Spacer()
                        }
                        .padding(TSTheme.Spacing.md)
                        .background(Color.orange.opacity(0.12))
                        .cornerRadius(TSTheme.Radius.md)
                        .padding(.horizontal, TSTheme.Spacing.xl)
                        .padding(.top, TSTheme.Spacing.sm)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Step content
                    TabView(selection: $vm.currentStep) {
                        ProducerStep1View(vm: vm).tag(ProducerOnboardingStep.basicInfo)
                        ProducerStep2View(vm: vm).tag(ProducerOnboardingStep.professional)
                        ProducerHandleStepView(vm: vm).tag(ProducerOnboardingStep.handle)
                        ProducerStep3View(vm: vm).tag(ProducerOnboardingStep.projects)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .animation(.easeInOut(duration: 0.3), value: vm.currentStep)

                    // Navigation buttons
                    navButtons
                        .padding(.horizontal, TSTheme.Spacing.xl)
                        .padding(.bottom, TSTheme.Spacing.xxl)
                }
            }
            .navigationBarHidden(true)
        }
    }

    // MARK: - Progress Header

    private var progressHeader: some View {
        VStack(spacing: TSTheme.Spacing.md) {
            HStack {
                // Logo mark
                Circle()
                    .fill(TSTheme.accentGradient)
                    .frame(width: 28, height: 28)
                    .overlay(Text("TS").font(.system(size: 10, weight: .black)).foregroundColor(.white))
                Text("Producer Setup")
                    .font(TSTheme.Font.callout)
                    .foregroundColor(TSTheme.textSecondary)
                Spacer()
                Text("\(vm.currentStep.rawValue + 1) / \(vm.totalSteps)")
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textTertiary)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.top, TSTheme.Spacing.xl)

            // Segmented progress
            HStack(spacing: 6) {
                ForEach(0..<vm.totalSteps, id: \.self) { i in
                    Capsule()
                        .fill(i <= vm.currentStep.rawValue ? TSTheme.accent : TSTheme.surfacePrimary)
                        .frame(height: 4)
                        .animation(.easeInOut(duration: 0.3), value: vm.currentStep)
                }
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
        }
        .padding(.bottom, TSTheme.Spacing.md)
    }

    // MARK: - Nav Buttons

    private var navButtons: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            if vm.currentStep.rawValue > 0 {
                Button {
                    vm.back()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.left")
                        Text("Back")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .foregroundColor(TSTheme.textSecondary)
                }
                .frame(maxWidth: 100)
            }

            if vm.currentStep == .projects {
                // Son adım — Save
                Button {
                    vm.save { onComplete() }
                } label: {
                    HStack {
                        if vm.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Text("Complete Setup")
                            Image(systemName: "checkmark.circle.fill")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlowButtonStyle())
                .disabled(vm.isLoading)
            } else {
                Button {
                    vm.next()
                } label: {
                    HStack(spacing: 6) {
                        Text("Continue")
                        Image(systemName: "arrow.right")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlowButtonStyle())
            }
        }
    }
}

// MARK: - Step 1: Temel Bilgiler

struct ProducerStep1View: View {
    @ObservedObject var vm: ProducerOnboardingViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {
                stepHeader(
                    icon: "person.fill",
                    title: "Basic Information",
                    subtitle: "Let talent know who you are"
                )

                VStack(spacing: TSTheme.Spacing.md) {
                    ProducerOnboardingField("First Name *", text: $vm.firstName)
                    ProducerOnboardingField("Last Name *", text: $vm.lastName)
                    ProducerOnboardingField("Age *", text: $vm.age, keyboardType: .numberPad)

                    // Email — otomatik, değiştirilemez
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Email")
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textSecondary)
                        HStack {
                            Text(vm.autoEmail)
                                .font(TSTheme.Font.body)
                                .foregroundColor(TSTheme.textSecondary)
                            Spacer()
                            Image(systemName: "lock.fill")
                                .font(.caption)
                                .foregroundColor(TSTheme.textTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(TSTheme.surfacePrimary.opacity(0.5))
                        .cornerRadius(TSTheme.Radius.md)
                    }

                    ProducerOnboardingField("Country *", text: $vm.country, placeholder: "e.g. Turkey, United States")
                    ProducerOnboardingField("City", text: $vm.city, placeholder: "e.g. Istanbul, Los Angeles")
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                Spacer().frame(height: 40)
            }
            .padding(.top, TSTheme.Spacing.lg)
        }
    }
}

// MARK: - Step 2: Profesyonel Bilgiler

struct ProducerStep2View: View {
    @ObservedObject var vm: ProducerOnboardingViewModel

    private let titleSuggestions = [
        "Executive Producer", "Producer", "Casting Director",
        "Casting Producer", "Line Producer", "Associate Producer",
        "Director", "Showrunner"
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {
                stepHeader(
                    icon: "briefcase.fill",
                    title: "Professional Info",
                    subtitle: "Your role and area of expertise"
                )

                VStack(spacing: TSTheme.Spacing.md) {
                    ProducerOnboardingField("Title *", text: $vm.title, placeholder: "e.g. Executive Producer")

                    // Hızlı seçim
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(titleSuggestions, id: \.self) { suggestion in
                                Button {
                                    vm.title = suggestion
                                } label: {
                                    Text(suggestion)
                                        .font(TSTheme.Font.caption)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(vm.title == suggestion ? TSTheme.accent.opacity(0.2) : TSTheme.surfacePrimary)
                                        .foregroundColor(vm.title == suggestion ? TSTheme.accent : TSTheme.textSecondary)
                                        .cornerRadius(TSTheme.Radius.full)
                                        .overlay(
                                            Capsule().stroke(vm.title == suggestion ? TSTheme.accent : Color.clear, lineWidth: 1)
                                        )
                                }
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)
                    }
                    .padding(.horizontal, -TSTheme.Spacing.xl)

                    ProducerOnboardingField("Company", text: $vm.company, placeholder: "Optional")
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                // Genre seçimi
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    Text("Specialties")
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                        .padding(.horizontal, TSTheme.Spacing.xl)

                    Text("What type of productions do you work on?")
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                        .padding(.horizontal, TSTheme.Spacing.xl)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(RealityShowGenre.allCases) { genre in
                            let selected = vm.selectedGenres.contains(genre)
                            Button {
                                if selected {
                                    vm.selectedGenres.removeAll { $0 == genre }
                                } else {
                                    vm.selectedGenres.append(genre)
                                }
                            } label: {
                                Text(genre.localizedName)
                                    .font(TSTheme.Font.caption)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: .infinity)
                                    .background(selected ? TSTheme.accent.opacity(0.15) : TSTheme.surfacePrimary)
                                    .foregroundColor(selected ? TSTheme.accent : TSTheme.textSecondary)
                                    .cornerRadius(TSTheme.Radius.md)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                            .stroke(selected ? TSTheme.accent : Color.clear, lineWidth: 1)
                                    )
                            }
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl)
                }

                Spacer().frame(height: 40)
            }
            .padding(.top, TSTheme.Spacing.lg)
        }
    }
}

// MARK: - Step 3: Handle (Optional)

struct ProducerHandleStepView: View {
    @ObservedObject var vm: ProducerOnboardingViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {
                stepHeader(
                    icon: "at",
                    title: "Choose a Handle",
                    subtitle: "A unique @username for your producer profile"
                )

                VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                    HStack(spacing: 4) {
                        Text("@")
                            .font(TSTheme.Font.title2)
                            .foregroundColor(TSTheme.accent)

                        TextField("username", text: $vm.handle)
                            .font(TSTheme.Font.title2)
                            .foregroundColor(TSTheme.textPrimary)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: vm.handle) { _, newValue in
                                let sanitized = newValue.lowercased()
                                    .replacingOccurrences(of: " ", with: "")
                                if sanitized != newValue {
                                    vm.handle = sanitized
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

                    // Status
                    handleStatusRow
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                // Info
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundColor(TSTheme.accent)
                    Text("This is optional. You can set it later in your profile settings.")
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                }
                .padding(TSTheme.Spacing.md)
                .background(TSTheme.accent.opacity(0.08))
                .cornerRadius(TSTheme.Radius.md)
                .padding(.horizontal, TSTheme.Spacing.xl)

                // Suggestions
                if vm.handle.isEmpty {
                    suggestionsSection
                }

                Spacer().frame(height: 40)
            }
            .padding(.top, TSTheme.Spacing.lg)
        }
    }

    @ViewBuilder
    private var handleStatusRow: some View {
        let h = vm.handle.trimmingCharacters(in: .whitespaces)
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
            Image(systemName: icon).font(.system(size: 12)).foregroundColor(color)
            Text(text).font(TSTheme.Font.caption).foregroundColor(color)
        }
    }

    private var handleBorderColor: Color {
        let h = vm.handle.trimmingCharacters(in: .whitespaces)
        if h.isEmpty || h.count < 3 { return TSTheme.surfaceTertiary }
        if vm.isCheckingHandle { return TSTheme.accent.opacity(0.4) }
        return vm.handleAvailable ? TSTheme.success : TSTheme.danger
    }

    private var suggestionsSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Text("Suggestions")
                .font(TSTheme.Font.caption).fontWeight(.semibold)
                .foregroundColor(TSTheme.textTertiary)
                .padding(.horizontal, TSTheme.Spacing.xl)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TSTheme.Spacing.sm) {
                    ForEach(suggestedHandles, id: \.self) { suggestion in
                        Button {
                            vm.handle = suggestion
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
                }.padding(.horizontal, TSTheme.Spacing.xl)
            }
        }
    }

    private var suggestedHandles: [String] {
        let first = vm.firstName.lowercased().trimmingCharacters(in: .whitespaces)
        let last = vm.lastName.lowercased().trimmingCharacters(in: .whitespaces)
        guard !first.isEmpty else { return [] }
        var suggestions: [String] = []
        if !last.isEmpty {
            suggestions.append("\(first)_\(last)")
            suggestions.append("\(first)\(last.prefix(1))")
        }
        if !vm.company.isEmpty {
            suggestions.append(vm.company.lowercased().replacingOccurrences(of: " ", with: ""))
        }
        suggestions.append("\(first)_casting")
        return suggestions
    }
}

// MARK: - Step 4: Projeler (Opsiyonel)

struct ProducerStep3View: View {
    @ObservedObject var vm: ProducerOnboardingViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {
                stepHeader(
                    icon: "film.stack.fill",
                    title: "Current Project",
                    subtitle: "Optional — you can add more later"
                )

                VStack(spacing: TSTheme.Spacing.md) {
                    // Opsiyonel açıklama
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundColor(TSTheme.accent)
                        Text("Skip this step if you don't have an active project right now.")
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.accent.opacity(0.08))
                    .cornerRadius(TSTheme.Radius.md)

                    ProducerOnboardingField("Project Title", text: $vm.activeProjectTitle, placeholder: "e.g. Survivor Season 3")
                    ProducerOnboardingField("Your Role", text: $vm.activeProjectRole, placeholder: "e.g. Executive Producer")

                    // Project type picker
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Project Type")
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textSecondary)
                        Picker("Project Type", selection: $vm.activeProjectType) {
                            ForEach(ProjectType.allCases) { type in
                                Text(type.localizedName).tag(type)
                            }
                        }
                        .pickerStyle(.menu)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(TSTheme.surfacePrimary)
                        .cornerRadius(TSTheme.Radius.md)
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.xl)

                Spacer().frame(height: 40)
            }
            .padding(.top, TSTheme.Spacing.lg)
        }
    }
}

// MARK: - Helpers

private func stepHeader(icon: String, title: String, subtitle: String) -> some View {
    HStack(spacing: TSTheme.Spacing.md) {
        ZStack {
            Circle()
                .fill(TSTheme.accent.opacity(0.12))
                .frame(width: 52, height: 52)
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(TSTheme.accentGradient)
        }
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(TSTheme.textPrimary)
            Text(subtitle)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textSecondary)
        }
        Spacer()
    }
    .padding(.horizontal, TSTheme.Spacing.xl)
}

// MARK: - Reusable Field

struct ProducerOnboardingField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var keyboardType: UIKeyboardType = .default

    init(_ label: String, text: Binding<String>, placeholder: String = "", keyboardType: UIKeyboardType = .default) {
        self.label = label
        self._text = text
        self.placeholder = placeholder.isEmpty ? label.replacingOccurrences(of: " *", with: "") : placeholder
        self.keyboardType = keyboardType
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textSecondary)
            TextField(placeholder, text: $text)
                .keyboardType(keyboardType)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.md)
                .foregroundColor(TSTheme.textPrimary)
        }
    }
}
