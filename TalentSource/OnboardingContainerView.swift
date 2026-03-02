// OnboardingContainerView.swift
// TalentSource
// Multi-Step Talent Onboarding Flow with Progress Indicator

import SwiftUI

struct OnboardingContainerView: View {

    @StateObject private var vm = OnboardingViewModel()
    @EnvironmentObject private var authVM: AuthViewModel
    let onComplete: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // ── Progress Header ──────────────
                    progressHeader
                    
                    // ── Validation Error Banner ──────
                    if vm.showErrors && !vm.validationErrors.isEmpty {
                        ValidationErrorBanner(errors: vm.validationErrors)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // ── Step Content ─────────────────
                    TabView(selection: $vm.currentStep) {
                        StepBasicInfoView(vm: vm)
                            .tag(OnboardingStep.basicInfo)
                        
                        StepPhysicalDetailsView(vm: vm)
                            .tag(OnboardingStep.physicalDetails)
                        
                        StepSkillsView(vm: vm)
                            .tag(OnboardingStep.skills)
                        
                        StepProjectTypesView(vm: vm)
                            .tag(OnboardingStep.projectTypes)
                        
                        StepMediaUploadView(vm: vm)
                            .tag(OnboardingStep.mediaUpload)

                        StepHandleView(vm: vm)
                            .tag(OnboardingStep.handle)

                        StepReviewView(vm: vm)
                            .tag(OnboardingStep.review)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .animation(.easeInOut(duration: 0.3), value: vm.currentStep)
                    
                    // ── Bottom Navigation ────────────
                    bottomNavigationBar
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(lz("talent_source"))
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.accent)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                        .foregroundColor(TSTheme.accent)
                        .fontWeight(.semibold)
                }
            }
        }
        .onChange(of: vm.onboardingCompleted) { _, completed in
            if completed { onComplete() }
        }
        .onAppear {
            // Auth'tan gelen email'i profile'a yaz, değiştirilemez
            if !authVM.email.isEmpty {
                vm.profile.email = authVM.email
            }
            // Yeni profil oluşturuluyor — önceki oturumun kilidini sıfırla
            UserDefaults.standard.removeObject(forKey: "ts_viewers_unlocked")
        }
    }
    
    // ── Progress Header ─────────────────────────────
    private var progressHeader: some View {
        VStack(spacing: TSTheme.Spacing.md) {
            // Step indicators
            HStack(spacing: TSTheme.Spacing.xs) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { step in
                    stepIndicator(step)
                }
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
            
            // Step title
            VStack(spacing: TSTheme.Spacing.xs) {
                Text(String(format: lz("step_counter"), vm.currentStep.rawValue + 1, vm.totalSteps))
                    .sectionHeader()
                
                Text(vm.currentStep.title)
                    .font(TSTheme.Font.title2)
                    .foregroundColor(TSTheme.textPrimary)
                
                Text(vm.currentStep.subtitle)
                    .font(TSTheme.Font.callout)
                    .foregroundColor(TSTheme.textSecondary)
            }
        }
        .padding(.vertical, TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary.opacity(0.5))
    }
    
    @ViewBuilder
    private func stepIndicator(_ step: OnboardingStep) -> some View {
        let isCurrent = step == vm.currentStep
        let isCompleted = vm.completedSteps.contains(step)
        
        Button {
            vm.goToStep(step)
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(
                            isCurrent ? TSTheme.accent :
                            isCompleted ? TSTheme.success :
                            TSTheme.surfaceTertiary
                        )
                        .frame(width: 32, height: 32)
                    
                    if isCompleted && !isCurrent {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    } else {
                        Image(systemName: step.icon)
                            .font(.system(size: 12))
                            .foregroundColor(isCurrent ? .white : TSTheme.textTertiary)
                    }
                }
                
                Text(step.title)
                    .font(.system(size: 8, weight: isCurrent ? .bold : .regular))
                    .foregroundColor(isCurrent ? TSTheme.accent : TSTheme.textTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .disabled(!isCompleted && step != vm.currentStep)
    }
    
    // ── Bottom Navigation Bar ───────────────────────
    private var bottomNavigationBar: some View {
        HStack(spacing: TSTheme.Spacing.lg) {
            if !vm.isFirstStep {
                Button {
                    vm.previousStep()
                } label: {
                    HStack {
                        Image(systemName: "chevron.left")
                        Text(lz("back"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            
            Button {
                if vm.isLastStep {
                    vm.submitProfile()
                } else {
                    vm.tryNextStep()
                }
            } label: {
                HStack {
                    if vm.isSaving {
                        ProgressView().tint(.white)
                    } else {
                        Text(vm.isLastStep ? "Submit Profile" : "Continue")
                        Image(systemName: vm.isLastStep ? "checkmark" : "chevron.right")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlowButtonStyle())
            .disabled(vm.isSaving)
        }
        .padding(TSTheme.Spacing.xl)
        .background(TSTheme.surfacePrimary)
    }
}


// MARK: - Validation Error Banner
struct ValidationErrorBanner: View {
    let errors: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(TSTheme.danger)
                    .font(.system(size: 14))
                Text(lz("please_fill_required"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(TSTheme.danger)
            }
            ForEach(errors, id: \.self) { error in
                HStack(spacing: 6) {
                    Circle()
                        .fill(TSTheme.danger)
                        .frame(width: 4, height: 4)
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(TSTheme.danger.opacity(0.85))
                }
                .padding(.leading, 22)
            }
        }
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.vertical, TSTheme.Spacing.md)
        .background(TSTheme.danger.opacity(0.08))
        .overlay(
            Rectangle()
                .fill(TSTheme.danger)
                .frame(width: 3),
            alignment: .leading
        )
    }
}
