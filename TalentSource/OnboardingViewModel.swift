// OnboardingViewModel.swift
// TalentSource
// Talent Onboarding Multi-Step Flow Controller

import SwiftUI
import UIKit
import Combine

// MARK: - Onboarding Steps
enum OnboardingStep: Int, CaseIterable {
    case basicInfo       = 0
    case physicalDetails = 1
    case skills          = 2
    case projectTypes    = 3
    case mediaUpload     = 4
    case handle          = 5
    case review          = 6

    var title: String {
        switch self {
        case .basicInfo:       return "Basic Info"
        case .physicalDetails: return "Physical Details"
        case .skills:          return "Skills & Personality"
        case .projectTypes:    return "Show Preferences"
        case .mediaUpload:     return "Photos & Videos"
        case .handle:          return "Your Handle"
        case .review:          return "Review & Submit"
        }
    }

    var subtitle: String {
        switch self {
        case .basicInfo:       return "Tell us about yourself"
        case .physicalDetails: return "Your look and physical stats"
        case .skills:          return "What makes you stand out on camera"
        case .projectTypes:    return "What kind of shows do you want to be on?"
        case .mediaUpload:     return "Show producers who you really are"
        case .handle:          return "Pick a unique @username"
        case .review:          return "Everything look good?"
        }
    }

    var icon: String {
        switch self {
        case .basicInfo:       return "person.fill"
        case .physicalDetails: return "figure.stand"
        case .skills:          return "star.fill"
        case .projectTypes:    return "film.stack.fill"
        case .mediaUpload:     return "photo.on.rectangle.angled"
        case .handle:          return "at"
        case .review:          return "checkmark.seal.fill"
        }
    }
}

// MARK: - Onboarding ViewModel
@MainActor
final class OnboardingViewModel: ObservableObject {
    
    // ── Step Navigation ─────────────────────────────
    @Published var currentStep: OnboardingStep = .basicInfo
    @Published var completedSteps: Set<OnboardingStep> = []
    
    // ── Profile Data ────────────────────────────────
    @Published var profile: TalentProfile = TalentProfile()
    @Published var pendingProfilePhoto: UIImage? = nil
    
    // ── UI State ────────────────────────────────────
    @Published var isLoading: Bool = false
    @Published var isSaving: Bool = false
    @Published var showError: Bool = false
    @Published var errorMessage: String = ""
    @Published var showPaymentSheet: Bool = false
    @Published var paymentCompleted: Bool = false
    @Published var onboardingCompleted: Bool = false

    // ── Validation ───────────────────────────────────
    @Published var attemptedSteps: Set<OnboardingStep> = []

    var showErrors: Bool { attemptedSteps.contains(currentStep) }

    var validationErrors: [String] {
        switch currentStep {
        case .basicInfo:
            var errs: [String] = []
            if vm_firstName.isEmpty  { errs.append("First name is required") }
            if vm_lastName.isEmpty   { errs.append("Last name is required") }
            if profile.age < 18      { errs.append("You must be at least 18 years old to register") }
            return errs
        case .physicalDetails:
            return []
        case .skills:
            var errs: [String] = []
            if profile.languages.isEmpty && profile.skills.isEmpty {
                errs.append("Add at least one language or special ability")
            }
            if profile.archetypes.isEmpty {
                errs.append("Select at least one on-screen persona")
            }
            if profile.personalityTags.isEmpty {
                errs.append("Select at least one personality tag")
            }
            return errs
        case .projectTypes:
            if profile.preferredGenres.isEmpty {
                return ["Select at least one show genre you want to appear in"]
            }
            return []
        case .handle:
            var errs: [String] = []
            let h = profile.handle.trimmingCharacters(in: .whitespaces)
            if h.isEmpty { errs.append("A handle is required") }
            else if h.count < 3 { errs.append("Handle must be at least 3 characters") }
            else if !handleIsValid(h) { errs.append("Handle can only contain letters, numbers, and underscores") }
            if !handleAvailable { errs.append("This handle is already taken") }
            return errs
        case .mediaUpload, .review:
            return []
        }
    }

    private var vm_firstName: String { profile.firstName.trimmingCharacters(in: .whitespaces) }
    private var vm_lastName:  String { profile.lastName.trimmingCharacters(in: .whitespaces) }
    private var vm_email:     String { profile.email.trimmingCharacters(in: .whitespaces) }
    
    // ── Skill Input Temporaries ─────────────────────
    @Published var newSkillName: String = ""
    @Published var newSkillCategory: SkillCategory = .acting
    @Published var newSkillYears: Int = 1
    
    @Published var newLanguage: Language = .english
    @Published var newLanguageProficiency: LanguageProficiency = .fluent
    
    @Published var newWorkTitle: String = ""
    @Published var newWorkGenre: RealityShowGenre = .adventure
    @Published var newWorkNetwork: TVNetwork = .netflix
    @Published var newWorkRole: ShowParticipationRole = .contestant
    @Published var newWorkSeason: String = ""
    @Published var newWorkYear: Int = Calendar.current.component(.year, from: Date())
    @Published var newWorkAchievement: String = ""
    
    private let firebase = FirebaseService.shared
    private let payment = PaymentService.shared
    
    // ── Computed ─────────────────────────────────────
    
    var totalSteps: Int { OnboardingStep.allCases.count }
    
    var progress: Double {
        Double(currentStep.rawValue + 1) / Double(totalSteps)
    }
    
    var canProceed: Bool {
        switch currentStep {
        case .basicInfo:
            return !profile.firstName.isEmpty &&
                   !profile.lastName.isEmpty &&
                   profile.age >= 18
        case .physicalDetails:
            return profile.heightCm > 0
        case .skills:
            return (!profile.skills.isEmpty || !profile.languages.isEmpty)
                && !profile.archetypes.isEmpty
                && !profile.personalityTags.isEmpty
        case .projectTypes:
            return !profile.preferredGenres.isEmpty
        case .mediaUpload:
            return true // Optional step
        case .handle:
            let h = profile.handle.trimmingCharacters(in: .whitespaces)
            return h.count >= 3 && handleIsValid(h) && handleAvailable
        case .review:
            return true
        }
    }
    
    // ── Handle Validation ──────────────────────────
    @Published var handleAvailable: Bool = true
    @Published var isCheckingHandle: Bool = false
    private var handleCheckTask: Task<Void, Never>?

    func checkHandleAvailability() {
        handleCheckTask?.cancel()
        let h = profile.handle.lowercased().trimmingCharacters(in: .whitespaces)
        guard h.count >= 3, handleIsValid(h) else {
            handleAvailable = true
            return
        }
        isCheckingHandle = true
        handleCheckTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000) // debounce
            guard !Task.isCancelled else { return }
            let available = await FirebaseService.shared.checkHandleAvailable(h)
            guard !Task.isCancelled else { return }
            handleAvailable = available
            isCheckingHandle = false
        }
    }

    private func handleIsValid(_ h: String) -> Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        return h.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    var isFirstStep: Bool { currentStep == .basicInfo }
    var isLastStep: Bool { currentStep == .review }
    
    // ── Navigation ──────────────────────────────────
    
    func tryNextStep() {
        attemptedSteps.insert(currentStep)
        guard canProceed else { return }   // blocked — errors now visible
        nextStep()
    }

    func nextStep() {
        completedSteps.insert(currentStep)

        guard let nextIndex = OnboardingStep(rawValue: currentStep.rawValue + 1) else {
            submitProfile()
            return
        }

        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = nextIndex
        }
    }
    
    func previousStep() {
        guard let prevIndex = OnboardingStep(rawValue: currentStep.rawValue - 1) else { return }
        
        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = prevIndex
        }
    }
    
    func goToStep(_ step: OnboardingStep) {
        // Only allow going to completed steps or current step
        if completedSteps.contains(step) || step == currentStep || step.rawValue <= currentStep.rawValue {
            withAnimation(.easeInOut(duration: 0.3)) {
                currentStep = step
            }
        }
    }
    
    // ── Skill Management ────────────────────────────
    
    func addSkill() {
        guard !newSkillName.isEmpty else { return }
        let skill = TalentSkill(
            category: newSkillCategory,
            name: newSkillName,
            yearsOfExperience: newSkillYears
        )
        profile.skills.append(skill)
        newSkillName = ""
        newSkillYears = 1
    }
    
    func removeSkill(at offsets: IndexSet) {
        profile.skills.remove(atOffsets: offsets)
    }
    
    // ── Language Management ──────────────────────────
    
    func addLanguage() {
        // Prevent duplicates
        guard !profile.languages.contains(where: { $0.language == newLanguage }) else { return }
        let lang = LanguageSkill(
            language: newLanguage,
            proficiency: newLanguageProficiency
        )
        profile.languages.append(lang)
    }
    
    func removeLanguage(at offsets: IndexSet) {
        profile.languages.remove(atOffsets: offsets)
    }
    
    // ── Work History ────────────────────────────────
    
    func addWorkEntry() {
        guard !newWorkTitle.isEmpty else { return }
        let entry = WorkHistoryEntry(
            showName: newWorkTitle,
            genre: newWorkGenre,
            network: newWorkNetwork,
            participationRole: newWorkRole,
            season: newWorkSeason,
            year: newWorkYear,
            achievement: newWorkAchievement
        )
        profile.workHistory.append(entry)
        newWorkTitle = ""
        newWorkSeason = ""
        newWorkAchievement = ""
    }
    
    func removeWorkEntry(at offsets: IndexSet) {
        profile.workHistory.remove(atOffsets: offsets)
    }
    
    // ── (Payment removed — profile creation is free) ─
    
    // ── Submit ──────────────────────────────────────
    
    func submitProfile() {
        Task {
            isSaving = true
            profile.updatedAt = Date()

            // ── 0a. Age gate — must be 18+ to register ────────────────────
            guard profile.age >= 18 else {
                showErrorMessage("You must be at least 18 years old to register.")
                isSaving = false
                return
            }

            // ── 0b. UID gate — never proceed without a real user ID ────────
            guard let uid = firebase.currentUserID else {
                showErrorMessage("You must be signed in to submit your profile.")
                isSaving = false
                return
            }

            // ── 1. Upload profile photo if user selected one ──────────────
            if let photo = pendingProfilePhoto {
                do {
                    let url = try await MediaUploadService.shared.uploadProfilePhoto(
                        userId: uid, image: photo
                    )
                    profile.profilePhotoURL = url
                    print("✅ UPLOAD profile photo success:", url)
                } catch {
                    print("❌ UPLOAD failed: profile photo —", error.localizedDescription)
                    showErrorMessage("Profile photo upload failed: \(error.localizedDescription)")
                    isSaving = false
                    return
                }
            }

            // ── 2. Push to shared store (immediate UI update) ─────────────
            ProfileStore.shared.update(profile)

            // ── 3. Save to Firestore ──────────────────────────────────────
            do {
                try await firebase.saveTalentProfile(profile)
                print("✅ [Onboarding] Profile saved to Firestore → \(uid)")
            } catch {
                print("❌ UPLOAD failed: Firestore save —", error.localizedDescription)
                showErrorMessage("Could not save profile: \(error.localizedDescription)")
                isSaving = false
                return
            }

            onboardingCompleted = true
            isSaving = false
        }
    }
    
    // ── Helpers ─────────────────────────────────────
    
    private func showErrorMessage(_ message: String) {
        errorMessage = message
        showError = true
    }
}

