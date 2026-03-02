// StepBasicInfoView.swift
// TalentSource — Onboarding Step 1
// Performance fix: local @State for text fields, sync to vm on submit/change

import SwiftUI
import PhotosUI

struct StepBasicInfoView: View {
    @ObservedObject var vm: OnboardingViewModel
    @State private var showCountryPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoUIImage: UIImage?

    // ── Local text state — avoids vm rerender on every keystroke ──────────────
    @State private var firstName    = ""
    @State private var lastName     = ""
    @State private var stageName    = ""
    @State private var phone        = ""
    @State private var city         = ""
    @State private var stateRegion  = ""

    private var e: Bool { vm.showErrors }

    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {

                // ── Profile Photo ────────────────────
                VStack(spacing: TSTheme.Spacing.md) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        ZStack {
                            Circle()
                                .fill(TSTheme.surfaceSecondary)
                                .frame(width: 100, height: 100)
                                .overlay(Circle().stroke(TSTheme.accent.opacity(0.4), lineWidth: 1.5))

                            if let img = photoUIImage {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 100, height: 100)
                                    .clipShape(Circle())
                            } else {
                                VStack(spacing: 6) {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(TSTheme.accent)
                                    Text(lz("add_photo"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(TSTheme.accent)
                                }
                            }

                            Circle()
                                .fill(TSTheme.accent)
                                .frame(width: 28, height: 28)
                                .overlay(Image(systemName: "pencil").font(.system(size: 12, weight: .bold)).foregroundColor(.white))
                                .offset(x: 34, y: 34)
                        }
                    }
                    .onChange(of: photoItem) { _, item in
                        Task {
                            guard let item else { return }
                            if let data = try? await item.loadTransferable(type: Data.self),
                               let uiImg = UIImage(data: data) {
                                // Store UIImage locally for preview; URL will be
                                // uploaded when profile is submitted (OnboardingViewModel.submitProfile)
                                photoUIImage = uiImg
                                vm.pendingProfilePhoto = uiImg
                                // Clear any stale remote URL while new image pending
                                vm.profile.profilePhotoURL = nil
                            }
                        }
                    }

                    if photoUIImage == nil {
                        Text(lz("tap_add_photo"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)
                    }
                }
                .padding(.top, TSTheme.Spacing.lg)

                // ── Personal Information ──────────────
                formSection(lz("section_personal")) {
                    ValidatedField(showError: e && firstName.trimmingCharacters(in: .whitespaces).isEmpty, errorMessage: "First name is required") {
                        TalentSourceTextField(icon: "person.fill", placeholder: lz("first_name"), text: $firstName)
                    }
                    ValidatedField(showError: e && lastName.trimmingCharacters(in: .whitespaces).isEmpty, errorMessage: "Last name is required") {
                        TalentSourceTextField(icon: "person.fill", placeholder: lz("last_name"), text: $lastName)
                    }
                    TalentSourceTextField(icon: "star.fill", placeholder: lz("stage_name"), text: $stageName)

                    // Email — readonly
                    HStack(spacing: TSTheme.Spacing.md) {
                        Image(systemName: "envelope.fill")
                            .foregroundColor(TSTheme.accent)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lz("email"))
                                .font(.system(size: 11))
                                .foregroundColor(TSTheme.textTertiary)
                            Text(vm.profile.email.isEmpty ? "Loading..." : vm.profile.email)
                                .font(TSTheme.Font.body)
                                .foregroundColor(TSTheme.textPrimary)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 11))
                                .foregroundColor(TSTheme.textTertiary)
                            Text(lz("auto_filled"))
                                .font(.system(size: 11))
                                .foregroundColor(TSTheme.textTertiary)
                        }
                    }
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary.opacity(0.5))
                    .cornerRadius(TSTheme.Radius.md)
                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md).stroke(TSTheme.border.opacity(0.5), lineWidth: 1))

                    TalentSourceTextField(icon: "phone.fill", placeholder: lz("phone"), text: $phone, keyboardType: .phonePad)
                }

                // ── Demographics ─────────────────────
                formSection(lz("section_demographics")) {
                    pickerRow("Gender", systemImage: "figure.stand") {
                        Picker("Gender", selection: $vm.profile.gender) {
                            ForEach(Gender.allCases) { g in Text(g.rawValue).tag(g) }
                        }
                        .tint(TSTheme.textPrimary)
                    }
                    pickerRow("Ethnicity", systemImage: "globe") {
                        Picker("Ethnicity", selection: $vm.profile.ethnicity) {
                            ForEach(Ethnicity.allCases) { e in Text(e.rawValue).tag(e) }
                        }
                        .tint(TSTheme.textPrimary)
                    }
                    DatePicker(
                        selection: $vm.profile.dateOfBirth,
                        in: ...Date(),
                        displayedComponents: .date
                    ) {
                        Label(lz("date_of_birth"), systemImage: "calendar")
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                    .datePickerStyle(.compact)
                    .tint(TSTheme.accent)
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                }

                // ── Location ─────────────────────────
                formSection(lz("section_location")) {
                    TalentSourceTextField(icon: "building.2.fill", placeholder: lz("city_residence"), text: $city)
                    TalentSourceTextField(icon: "map.fill", placeholder: lz("state_region"), text: $stateRegion)

                    Button { showCountryPicker = true } label: {
                        HStack {
                            if let country = CountryEntry.find(code: vm.profile.countryCode) {
                                Text(country.flag).font(.title3)
                                Text(country.name)
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textPrimary)
                            } else {
                                Image(systemName: "globe.americas.fill")
                                    .foregroundColor(TSTheme.textTertiary)
                                Text(lz("select_country"))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textTertiary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12))
                                .foregroundColor(TSTheme.textTertiary)
                        }
                        .padding(TSTheme.Spacing.lg)
                        .background(TSTheme.surfacePrimary)
                        .cornerRadius(TSTheme.Radius.md)
                    }
                }

                // ── Professional Status ───────────────
                formSection(lz("section_pro_status")) {
                    pickerRow("Union Status", systemImage: "checkmark.seal.fill") {
                        Picker("Union", selection: $vm.profile.unionStatus) {
                            ForEach(UnionStatus.allCases, id: \.self) { u in Text(u.rawValue).tag(u) }
                        }
                        .tint(TSTheme.textPrimary)
                    }
                    pickerRow("Availability", systemImage: "calendar.badge.clock") {
                        Picker("Availability", selection: $vm.profile.availability) {
                            ForEach(AvailabilityStatus.allCases) { a in Text(a.rawValue).tag(a) }
                        }
                        .tint(vm.profile.availability.color)
                    }

                    HStack(spacing: TSTheme.Spacing.sm) {
                        Image(systemName: "info.circle.fill")
                            .foregroundColor(TSTheme.info)
                            .font(.system(size: 16))
                        Text(lz("fame_tier_desc"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.info.opacity(0.08))
                    .cornerRadius(TSTheme.Radius.md)
                }

                Spacer().frame(height: 100)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { syncFromVM() }
        // Sync local state → vm only when text field editing ends (not every keystroke)
        .onChange(of: firstName)    { _, v in vm.profile.firstName = v }
        .onChange(of: lastName)     { _, v in vm.profile.lastName = v }
        .onChange(of: stageName)    { _, v in vm.profile.stageName = v.isEmpty ? nil : v }
        .onChange(of: phone)        { _, v in vm.profile.phone = v }
        .onChange(of: city)         { _, v in vm.profile.cityOfResidence = v }
        .onChange(of: stateRegion)  { _, v in vm.profile.stateOrCountry = v }
        .sheet(isPresented: $showCountryPicker) {
            CountryPickerSheet(selectedCode: $vm.profile.countryCode)
        }
    }

    private func syncFromVM() {
        firstName   = vm.profile.firstName
        lastName    = vm.profile.lastName
        stageName   = vm.profile.stageName ?? ""
        phone       = vm.profile.phone
        city        = vm.profile.cityOfResidence
        stateRegion = vm.profile.stateOrCountry
    }

    @ViewBuilder
    private func formSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(title).sectionHeader().padding(.leading, 4)
            content()
        }
    }

    @ViewBuilder
    private func pickerRow<Content: View>(_ label: String, systemImage: String, @ViewBuilder picker: () -> Content) -> some View {
        HStack {
            Label(label, systemImage: systemImage)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
            Spacer()
            picker()
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
    }
}

// MARK: - Country Picker Sheet
struct CountryPickerSheet: View {
    @Binding var selectedCode: String
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filtered: [CountryEntry] {
        searchText.isEmpty ? CountryEntry.all
            : CountryEntry.all.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                List {
                    ForEach(filtered) { country in
                        Button {
                            selectedCode = country.id
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Text(country.flag).font(.title2)
                                Text(country.name)
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                if selectedCode == country.id {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(TSTheme.accent)
                                        .font(.system(size: 14, weight: .semibold))
                                }
                            }
                        }
                        .listRowBackground(TSTheme.surfacePrimary)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .searchable(text: $searchText, prompt: "Search country")
            }
            .navigationTitle(lz("country_citizenship"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundColor(TSTheme.accent)
                }
            }
        }
    }
}

// MARK: - ValidatedField Wrapper
struct ValidatedField<Content: View>: View {
    let showError: Bool
    let errorMessage: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            content()
                .overlay(
                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                        .stroke(showError ? TSTheme.danger : Color.clear, lineWidth: 1.5)
                )

            if showError {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(TSTheme.danger)
                    Text(errorMessage)
                        .font(.system(size: 12))
                        .foregroundColor(TSTheme.danger)
                }
                .padding(.horizontal, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showError)
    }
}

