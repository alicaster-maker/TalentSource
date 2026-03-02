// StepPhysicalDetailsView.swift
// TalentSource
// Onboarding Step 2 — Physical Attributes

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct StepPhysicalDetailsView: View {
    @ObservedObject var vm: OnboardingViewModel
    
    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {
                
                // ── Measurements ─────────────────────
                sectionBlock("MEASUREMENTS") {
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                        Label("Height: \(vm.profile.heightCm) cm", systemImage: "ruler.fill")
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textPrimary)
                        
                        Slider(value: Binding(
                            get: { Double(vm.profile.heightCm) },
                            set: { vm.profile.heightCm = Int($0) }
                        ), in: 120...220, step: 1)
                        .tint(TSTheme.accent)
                    }
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                    
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                        Label("Weight: \(String(format: "%.0f", vm.profile.weightKg)) kg", systemImage: "scalemass.fill")
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textPrimary)
                        
                        Slider(value: $vm.profile.weightKg, in: 40...150, step: 0.5)
                            .tint(TSTheme.accent)
                    }
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                }
                
                // ── Appearance ───────────────────────
                sectionBlock("APPEARANCE") {
                    inlinePicker("Eye Color", icon: "eye.fill") {
                        Picker("", selection: $vm.profile.eyeColor) {
                            ForEach(EyeColor.allCases) { c in
                                Text(c.rawValue.capitalized).tag(c)
                            }
                        }
                        .tint(TSTheme.textPrimary)
                    }
                    
                    inlinePicker("Hair Color", icon: "comb.fill") {
                        Picker("", selection: $vm.profile.hairColor) {
                            ForEach(HairColor.allCases) { c in
                                Text(c.rawValue.capitalized).tag(c)
                            }
                        }
                        .tint(TSTheme.textPrimary)
                    }
                    
                    inlinePicker("Body Type", icon: "figure.stand") {
                        Picker("", selection: $vm.profile.bodyType) {
                            ForEach(BodyType.allCases) { b in
                                Text(b.rawValue).tag(b)
                            }
                        }
                        .tint(TSTheme.textPrimary)
                    }
                }
                
                // ── Sizes ────────────────────────────
                sectionBlock("SIZES (optional)") {
                    TalentSourceTextField(icon: "shoe.fill", placeholder: lz("shoe_size"), text: $vm.profile.shoeSize)
                    TalentSourceTextField(icon: "tshirt.fill", placeholder: lz("chest_size"), text: $vm.profile.chestSize)
                    TalentSourceTextField(icon: "ruler.fill", placeholder: lz("waist_size"), text: $vm.profile.waistSize)
                }
                
                // ── Distinguishing Features ──────────
                sectionBlock("DISTINGUISHING FEATURES") {
                    TalentSourceTextField(icon: "drop.fill", placeholder: lz("tattoos"), text: Binding(
                        get: { vm.profile.tattoos ?? "" },
                        set: { vm.profile.tattoos = $0.isEmpty ? nil : $0 }
                    ))
                    TalentSourceTextField(icon: "circle.circle.fill", placeholder: lz("piercings"), text: Binding(
                        get: { vm.profile.piercings ?? "" },
                        set: { vm.profile.piercings = $0.isEmpty ? nil : $0 }
                    ))
                    TalentSourceTextField(icon: "sparkles", placeholder: lz("other_features"), text: Binding(
                        get: { vm.profile.distinguishingFeatures ?? "" },
                        set: { vm.profile.distinguishingFeatures = $0.isEmpty ? nil : $0 }
                    ))
                }
                
                // ── Visa & Travel ────────────────────
                sectionBlock("VISA & TRAVEL") {
                    toggleRow("Willing to Relocate", icon: "airplane.departure", isOn: $vm.profile.willingToRelocate)
                    toggleRow("Willing to Travel", icon: "suitcase.fill", isOn: $vm.profile.willingToTravel)
                    toggleRow("Driver's License", icon: "car.fill", isOn: $vm.profile.driversLicense)
                    
                    // US Visa
                    VisaEntryRow(
                        label: "US Visa",
                        icon: "🇺🇸",
                        entry: $vm.profile.usVisa
                    )
                    
                    // European Visa
                    VisaEntryRow(
                        label: "European Visa",
                        icon: "🇪🇺",
                        entry: $vm.profile.europeanVisa
                    )
                }
                
                // ── Medical Notes ────────────────────
                sectionBlock("MEDICAL & COMFORT NOTES") {
                    TalentSourceTextField(icon: "cross.case.fill", placeholder: lz("allergies"), text: Binding(
                        get: { vm.profile.medicalNotes.allergies.joined(separator: ", ") },
                        set: { vm.profile.medicalNotes.allergies = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
                    ))
                    TalentSourceTextField(icon: "exclamationmark.triangle.fill", placeholder: lz("phobias"), text: Binding(
                        get: { vm.profile.medicalNotes.phobias.joined(separator: ", ") },
                        set: { vm.profile.medicalNotes.phobias = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
                    ))
                    
                    toggleRow("Can Swim", icon: "figure.pool.swim", isOn: $vm.profile.medicalNotes.canSwim)
                    toggleRow("Comfortable with Heights", icon: "mountain.2.fill", isOn: $vm.profile.medicalNotes.comfortWithHeights)
                    toggleRow("Comfortable with Animals", icon: "pawprint.fill", isOn: $vm.profile.medicalNotes.comfortWithAnimals)
                    toggleRow("Comfortable with Firearms (Props)", icon: "scope", isOn: $vm.profile.medicalNotes.comfortWithFirearms)
                }
                
                Spacer().frame(height: 100)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.top, TSTheme.Spacing.lg)
        }
        .scrollDismissesKeyboard(.interactively)
    }
    
    // ── Helpers ──────────────────────────────────────
    
    @ViewBuilder
    private func sectionBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(title).sectionHeader().padding(.leading, 4)
            content()
        }
    }
    
    @ViewBuilder
    private func inlinePicker<Content: View>(_ label: String, icon: String, @ViewBuilder picker: () -> Content) -> some View {
        HStack {
            Label(label, systemImage: icon)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
            Spacer()
            picker()
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
    }
    
    @ViewBuilder
    private func toggleRow(_ label: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Label(label, systemImage: icon)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
        }
        .tint(TSTheme.accent)
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
    }
}

// ═══════════════════════════════════════════════════════
// MARK: - Step 3: Skills & Languages
// ═══════════════════════════════════════════════════════

struct StepSkillsView: View {
    @ObservedObject var vm: OnboardingViewModel
    // Local copies prevent full-view rerender on every keystroke in text fields
    // They sync back to vm via onChange
    
    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {
                
                // ── Languages ────────────────────────
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    HStack {
                        Text(lz("languages_section")).sectionHeader().padding(.leading, 4)
                        if vm.showErrors && vm.profile.languages.isEmpty && vm.profile.skills.isEmpty {
                            Spacer()
                            Text(lz("required")).font(.system(size: 11, weight: .semibold))
                                .foregroundColor(TSTheme.danger)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(TSTheme.danger.opacity(0.1))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                    
                    // Add language row
                    VStack(spacing: TSTheme.Spacing.sm) {
                        HStack(spacing: TSTheme.Spacing.sm) {
                            Image(systemName: "globe")
                                .foregroundColor(TSTheme.accent)
                                .frame(width: 20)
                            Picker("Language", selection: $vm.newLanguage) {
                                ForEach(Language.allCases) { l in
                                    Text("\(l.flag) \(l.rawValue)").tag(l)
                                }
                            }
                            .tint(TSTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .clipped()
                        }

                        Divider().background(TSTheme.border)

                        HStack(spacing: TSTheme.Spacing.sm) {
                            Image(systemName: "chart.bar.fill")
                                .foregroundColor(TSTheme.accent)
                                .frame(width: 20)
                            Picker("Level", selection: $vm.newLanguageProficiency) {
                                ForEach(LanguageProficiency.allCases, id: \.self) { p in
                                    Text(p.rawValue).tag(p)
                                }
                            }
                            .tint(TSTheme.accent)
                            .frame(maxWidth: .infinity)
                        }

                        Button {
                            vm.addLanguage()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                Text(lz("add_language"))
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .foregroundColor(.white)
                            .background(TSTheme.accent)
                            .cornerRadius(TSTheme.Radius.md)
                        }
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                    
                    // Listed languages
                    ForEach(vm.profile.languages) { lang in
                        HStack {
                            Text(lang.language.flag)
                            Text(lang.language.rawValue)
                                .font(TSTheme.Font.body)
                                .foregroundColor(TSTheme.textPrimary)
                            Spacer()
                            Text(lang.proficiency.rawValue)
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(TSTheme.accent.opacity(0.15))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                        .padding(TSTheme.Spacing.md)
                        .background(TSTheme.surfacePrimary)
                        .cornerRadius(TSTheme.Radius.sm)
                    }
                    .onDelete(perform: vm.removeLanguage)
                }
                
                // ── On-Screen Persona ───────────────
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    HStack {
                        Text(lz("on_screen_persona")).sectionHeader().padding(.leading, 4)
                        if vm.showErrors && vm.profile.archetypes.isEmpty {
                            Spacer()
                            Text(lz("required")).font(.system(size: 11, weight: .semibold))
                                .foregroundColor(TSTheme.danger)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(TSTheme.danger.opacity(0.1))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                    Text(lz("on_camera_desc"))
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary).padding(.leading, 4)

                    ArchetypePickerGrid(selectedArchetypes: $vm.profile.archetypes)
                        .overlay(
                            RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                .stroke(vm.showErrors && vm.profile.archetypes.isEmpty ? TSTheme.danger.opacity(0.4) : Color.clear, lineWidth: 1.5)
                        )
                }

                // ── Personality Tags ─────────────────
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    HStack {
                        Text(lz("personality_tags")).sectionHeader().padding(.leading, 4)
                        if vm.showErrors && vm.profile.personalityTags.isEmpty {
                            Spacer()
                            Text(lz("required")).font(.system(size: 11, weight: .semibold))
                                .foregroundColor(TSTheme.danger)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(TSTheme.danger.opacity(0.1))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                    Text(lz("words_describe_you"))
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary).padding(.leading, 4)

                    let suggestions = ["Outgoing", "Competitive", "Funny", "Adventurous", "Dramatic", "Calm", "Strategic", "Emotional", "Charismatic", "Unpredictable", "Loyal", "Flirtatious", "Stubborn", "Kind-hearted", "Ambitious"]

                    FlexibleTagGrid(
                        tags: vm.profile.personalityTags,
                        suggestions: suggestions,
                        onAdd: { tag in
                            if !vm.profile.personalityTags.contains(tag) {
                                vm.profile.personalityTags.append(tag)
                            }
                        },
                        onRemove: { tag in vm.profile.personalityTags.removeAll { $0 == tag } }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                            .stroke(vm.showErrors && vm.profile.personalityTags.isEmpty ? TSTheme.danger.opacity(0.4) : Color.clear, lineWidth: 1.5)
                    )
                }

                // ── Special Abilities ────────────────
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    Text(lz("special_abilities")).sectionHeader().padding(.leading, 4)
                    Text(lz("reality_talents"))
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary).padding(.leading, 4)

                    let specialSuggestions = ["Singing", "Dancing", "Cooking", "Martial Arts", "Swimming", "Climbing", "Surfing", "Public Speaking", "Improv Comedy", "Card Games", "Puzzle Solving", "Archery", "Horse Riding", "Skydiving", "Parkour", "Yoga"]

                    FlexibleTagGrid(
                        tags: vm.profile.skills.map { $0.name },
                        suggestions: specialSuggestions,
                        onAdd: { tag in
                            if !vm.profile.skills.contains(where: { $0.name == tag }) {
                                let skill = TalentSkill(category: .other, name: tag)
                                vm.profile.skills.append(skill)
                            }
                        },
                        onRemove: { tag in vm.profile.skills.removeAll { $0.name == tag } }
                    )
                }
                
                // ── TV/Reality Show History ─────────
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lz("section_work_history")).sectionHeader().padding(.leading, 4)
                        Text(lz("work_history_subtitle"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)
                            .padding(.leading, 4)
                    }

                    VStack(spacing: TSTheme.Spacing.md) {
                        // Show Name
                        TalentSourceTextField(
                            icon: "tv.fill",
                            placeholder: lz("show_name_placeholder"),
                            text: $vm.newWorkTitle
                        )

                        // Genre + Network row
                        HStack(spacing: TSTheme.Spacing.sm) {
                            // Genre
                            Menu {
                                ForEach(RealityShowGenre.allCases) { g in
                                    Button {
                                        vm.newWorkGenre = g
                                    } label: {
                                        Label(g.localizedName, systemImage: g.icon)
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: vm.newWorkGenre.icon)
                                        .font(.system(size: 13))
                                    Text(vm.newWorkGenre.localizedName)
                                        .font(TSTheme.Font.caption)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down").font(.system(size: 10))
                                }
                                .foregroundColor(TSTheme.textPrimary)
                                .padding(.horizontal, 10).padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(TSTheme.surfaceSecondary)
                                .cornerRadius(TSTheme.Radius.md)
                                .overlay(
                                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                        .stroke(TSTheme.border, lineWidth: 0.5)
                                )
                            }

                            // Network
                            Menu {
                                ForEach(TVNetwork.allCases) { n in
                                    Button { vm.newWorkNetwork = n } label: {
                                        Text(n.rawValue)
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.tv")
                                        .font(.system(size: 13))
                                    Text(vm.newWorkNetwork.rawValue)
                                        .font(TSTheme.Font.caption)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down").font(.system(size: 10))
                                }
                                .foregroundColor(TSTheme.textPrimary)
                                .padding(.horizontal, 10).padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(TSTheme.surfaceSecondary)
                                .cornerRadius(TSTheme.Radius.md)
                                .overlay(
                                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                        .stroke(TSTheme.border, lineWidth: 0.5)
                                )
                            }
                        }

                        // Participation role
                        Menu {
                            ForEach(ShowParticipationRole.allCases) { r in
                                Button { vm.newWorkRole = r } label: {
                                    Label(r.localizedName, systemImage: r.icon)
                                }
                            }
                        } label: {
                            HStack {
                                Image(systemName: vm.newWorkRole.icon)
                                    .foregroundColor(TSTheme.accent)
                                    .frame(width: 20)
                                Text(vm.newWorkRole.localizedName)
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 11))
                                    .foregroundColor(TSTheme.textTertiary)
                            }
                            .padding(.horizontal, TSTheme.Spacing.md)
                            .padding(.vertical, 12)
                            .background(TSTheme.surfaceSecondary)
                            .cornerRadius(TSTheme.Radius.md)
                            .overlay(
                                RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                    .stroke(TSTheme.border, lineWidth: 0.5)
                            )
                        }

                        // Season + Year row
                        HStack(spacing: TSTheme.Spacing.sm) {
                            TalentSourceTextField(
                                icon: "number",
                                placeholder: lz("season_placeholder"),
                                text: $vm.newWorkSeason
                            )
                            Picker(lz("year"), selection: $vm.newWorkYear) {
                                ForEach((2000...Calendar.current.component(.year, from: Date())).reversed(), id: \.self) {
                                    Text(String($0)).tag($0)
                                }
                            }
                            .tint(TSTheme.accent)
                            .padding(.horizontal, 10).padding(.vertical, 10)
                            .background(TSTheme.surfaceSecondary)
                            .cornerRadius(TSTheme.Radius.md)
                            .overlay(
                                RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                    .stroke(TSTheme.border, lineWidth: 0.5)
                            )
                        }

                        // Achievement (optional)
                        TalentSourceTextField(
                            icon: "star.fill",
                            placeholder: lz("achievement_placeholder"),
                            text: $vm.newWorkAchievement
                        )

                        Button {
                            vm.addWorkEntry()
                        } label: {
                            Label(lz("add_show"), systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(vm.newWorkTitle.isEmpty)
                    }
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)

                    // Existing entries
                    ForEach(vm.profile.workHistory) { work in
                        WorkHistoryCard(work: work)
                    }
                    .onDelete { vm.profile.workHistory.remove(atOffsets: $0) }
                }
                
                Spacer().frame(height: 100)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.top, TSTheme.Spacing.lg)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - Archetype Picker Grid
struct ArchetypePickerGrid: View, Equatable {
    static func == (lhs: ArchetypePickerGrid, rhs: ArchetypePickerGrid) -> Bool {
        lhs.selectedArchetypes == rhs.selectedArchetypes
    }
    @Binding var selectedArchetypes: [Archetype]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: TSTheme.Spacing.sm) {
            ForEach(Archetype.allCases) { archetype in
                archetypeButton(archetype)
            }
        }
    }

    @ViewBuilder
    private func archetypeButton(_ archetype: Archetype) -> some View {
        let selected = selectedArchetypes.contains(archetype)
        Button {
            if selected {
                selectedArchetypes.removeAll { $0 == archetype }
            } else if selectedArchetypes.count < 3 {
                selectedArchetypes.append(archetype)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: archetype.icon)
                    .font(.system(size: 13))
                    .foregroundColor(selected ? .white : archetype.color)
                Text(archetype.rawValue)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(selected ? .white : TSTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(selected ? archetype.color : TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                    .stroke(selected ? archetype.color : TSTheme.border, lineWidth: 1)
            )
        }
    }
}


// MARK: - Flexible Tag Grid (reusable)
struct FlexibleTagGrid: View {
    let tags: [String]
    let suggestions: [String]
    let onAdd: (String) -> Void
    let onRemove: (String) -> Void
    @State private var customInput = ""
    // Note: Equatable not used here due to closures, but LazyVGrid handles perf

    var unselectedSuggestions: [String] { suggestions.filter { !tags.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            // Selected tags
            if !tags.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(tags, id: \.self) { tag in
                        HStack(spacing: 4) {
                            Text(tag).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                            Button { onRemove(tag) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(.white.opacity(0.8))
                            }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(TSTheme.accent)
                        .cornerRadius(TSTheme.Radius.full)
                    }
                }
            }

            // Suggestions
            FlowLayout(spacing: 8) {
                ForEach(unselectedSuggestions.prefix(12), id: \.self) { tag in
                    Button { onAdd(tag) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus").font(.system(size: 9))
                            Text(tag).font(.system(size: 13))
                        }
                        .foregroundColor(TSTheme.textSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(TSTheme.surfaceSecondary)
                        .cornerRadius(TSTheme.Radius.full)
                        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.full).stroke(TSTheme.border, lineWidth: 1))
                    }
                }
            }

            // Custom input
            HStack {
                TextField("Add your own...", text: $customInput)
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                    .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
                    .submitLabel(.done)
                    .onSubmit {
                        let t = customInput.trimmingCharacters(in: .whitespaces)
                        if !t.isEmpty { onAdd(t); customInput = "" }
                    }
                Button {
                    let t = customInput.trimmingCharacters(in: .whitespaces)
                    if !t.isEmpty { onAdd(t); customInput = "" }
                } label: {
                    Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent).font(.title3)
                }
            }
        }
    }
}

// MARK: - Flow Layout
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        var currentX: CGFloat = 0; var currentY: CGFloat = 0; var rowHeight: CGFloat = 0; var totalHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if currentX + size.width > width && currentX > 0 {
                currentX = 0; currentY += rowHeight + spacing; rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
        totalHeight = currentY + rowHeight
        return CGSize(width: width, height: totalHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX: CGFloat = bounds.minX; var currentY: CGFloat = bounds.minY; var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX; currentY += rowHeight + spacing; rowHeight = 0
            }
            view.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
    }
}


// ═══════════════════════════════════════════════════════
// MARK: - Step 4: Media Upload
// ═══════════════════════════════════════════════════════

struct StepMediaUploadView: View {
    @ObservedObject var vm: OnboardingViewModel
    @StateObject private var payment = PaymentService.shared
    @State private var showMediaPaywall    = false
    @State private var showSelfTapeSheet   = false

    // Headshots
    @State private var showHeadshotPicker  = false
    @State private var headshotItems: [PhotosPickerItem] = []
    @State private var headshotUploadState: String? = nil   // progress message

    // Resume
    @State private var showResumePicker    = false
    @State private var resumeUploadState: String? = nil


    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {

                // ── Media Free Banner ────────────────
                HStack(spacing: TSTheme.Spacing.sm) {
                    Image(systemName: "checkmark.seal.fill").foregroundColor(TSTheme.success)
                    Text(lz("media_free_desc"))
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.success)
                    Spacer()
                }
                .padding(TSTheme.Spacing.md).background(TSTheme.success.opacity(0.08))
                .cornerRadius(TSTheme.Radius.md)

                // ── Self-Tape Video (new system) ─────
                Button { showSelfTapeSheet = true } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(vm.profile.selfTapeVideoURL != nil
                                      ? TSTheme.success.opacity(0.12)
                                      : TSTheme.accent.opacity(0.12))
                                .frame(width: 44, height: 44)
                            Image(systemName: vm.profile.selfTapeVideoURL != nil
                                  ? "checkmark.circle.fill" : "video.badge.plus")
                                .foregroundColor(vm.profile.selfTapeVideoURL != nil
                                                 ? TSTheme.success : TSTheme.accent)
                                .font(.system(size: 20))
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(lz("self_tape_nav_title"))
                                .font(TSTheme.Font.headline)
                                .foregroundColor(TSTheme.textPrimary)
                            Text(vm.profile.selfTapeVideoURL != nil
                                 ? lz("self_tape_uploaded")
                                 : lz("self_tape_desc_short"))
                                .font(TSTheme.Font.caption)
                                .foregroundColor(vm.profile.selfTapeVideoURL != nil
                                                 ? TSTheme.success : TSTheme.textTertiary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: vm.profile.selfTapeVideoURL != nil
                              ? "arrow.triangle.2.circlepath" : "plus.circle.fill")
                            .foregroundColor(TSTheme.accent)
                            .font(.system(size: 16))
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(vm.profile.selfTapeVideoURL != nil
                                ? TSTheme.success.opacity(0.06) : TSTheme.surfaceSecondary)
                    .cornerRadius(TSTheme.Radius.md)
                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                        .stroke(vm.profile.selfTapeVideoURL != nil
                                ? TSTheme.success.opacity(0.3) : Color.clear, lineWidth: 1))
                }
                .sheet(isPresented: $showSelfTapeSheet) {
                    SelfTapeUploadSheet(
                        currentVideoURL: $vm.profile.selfTapeVideoURL,
                        uploadedAt: $vm.profile.selfTapeUploadedAt,
                        talent: vm.profile
                    )
                }

                // ── Headshots ────────────────────────
                PhotosPicker(
                    selection: $headshotItems,
                    maxSelectionCount: 6,
                    matching: .images
                ) {
                    VStack(spacing: TSTheme.Spacing.sm) {
                        ZStack {
                            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                .strokeBorder(
                                    !vm.profile.headshotURLs.isEmpty ? TSTheme.success : TSTheme.border,
                                    style: StrokeStyle(lineWidth: 1.5, dash: !vm.profile.headshotURLs.isEmpty ? [] : [8])
                                )
                                .frame(height: 110)
                                .background(
                                    RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                        .fill(TSTheme.surfacePrimary)
                                )
                            VStack(spacing: 6) {
                                Image(systemName: !vm.profile.headshotURLs.isEmpty ? "checkmark.circle.fill" : "photo.on.rectangle.angled")
                                    .font(.system(size: 28))
                                    .foregroundColor(!vm.profile.headshotURLs.isEmpty ? TSTheme.success : TSTheme.textTertiary)
                                Text(headshotUploadState ?? "Headshots").font(TSTheme.Font.headline)
                                    .foregroundColor(TSTheme.textPrimary)
                                Text(vm.profile.headshotURLs.isEmpty
                                     ? "Up to 6 professional photos"
                                     : "\(vm.profile.headshotURLs.count) photo(s) uploaded")
                                    .font(TSTheme.Font.micro)
                                    .foregroundColor(TSTheme.textTertiary)
                            }
                        }
                    }
                }
                .onChange(of: headshotItems) { _, items in
                    guard !items.isEmpty else { return }
                    Task { @MainActor in
                        headshotUploadState = "Loading…"
                        var images: [UIImage] = []
                        for item in items {
                            if let data = try? await item.loadTransferable(type: Data.self),
                               let img = UIImage(data: data) {
                                images.append(img)
                            }
                        }
                        guard let uid = FirebaseService.shared.currentUserID else {
                            print("❌ UPLOAD failed: headshots — no authenticated user ID")
                            vm.showError = true
                            vm.errorMessage = "Session expired. Please sign in again."
                            headshotUploadState = nil
                            headshotItems = []
                            return
                        }
                        headshotUploadState = "Uploading…"
                        do {
                            let urls = try await MediaUploadService.shared.uploadHeadshots(
                                userId: uid, images: images) { prog in
                                headshotUploadState = prog.label
                            }
                            vm.profile.headshotURLs = urls
                            headshotUploadState = nil
                            for url in urls { print("✅ UPLOAD headshot success:", url) }
                            // Immediately persist to Firestore so headshots survive navigation
                            ProfileStore.shared.updateAndSync(vm.profile)
                        } catch {
                            print("❌ UPLOAD failed: headshots —", error.localizedDescription)
                            vm.showError = true
                            vm.errorMessage = "Headshot upload failed: \(error.localizedDescription)"
                            headshotUploadState = nil
                        }
                        headshotItems = []
                    }
                }

                // ── Resume ───────────────────────────
                Button {
                    showResumePicker = true
                } label: {
                    uploadBlock(
                        title: resumeUploadState ?? "Resume / CV",
                        subtitle: vm.profile.resumeURL == nil
                            ? "PDF format — always free"
                            : "Resume uploaded ✓",
                        icon: "doc.text.fill",
                        isPremium: false,
                        hasContent: vm.profile.resumeURL != nil,
                        locked: false,
                        onTap: {}
                    )
                }
                .fileImporter(
                    isPresented: $showResumePicker,
                    allowedContentTypes: [.pdf],
                    allowsMultipleSelection: false
                ) { result in
                    Task {
                        guard let url = try? result.get().first else { return }
                        guard url.startAccessingSecurityScopedResource() else { return }
                        defer { url.stopAccessingSecurityScopedResource() }
                        guard let data = try? Data(contentsOf: url) else { return }
                        guard let uid = FirebaseService.shared.currentUserID else {
                            print("❌ UPLOAD failed: resume — no authenticated user ID")
                            vm.showError = true
                            vm.errorMessage = "Session expired. Please sign in again."
                            resumeUploadState = nil
                            return
                        }
                        resumeUploadState = "Uploading…"
                        do {
                            let remoteURL = try await MediaUploadService.shared.uploadResume(
                                userId: uid, pdfData: data) { prog in
                                resumeUploadState = prog.label
                            }
                            vm.profile.resumeURL = remoteURL
                            resumeUploadState = nil
                            print("✅ UPLOAD resume success:", remoteURL)
                        } catch {
                            print("❌ UPLOAD failed: resume —", error.localizedDescription)
                            vm.showError = true
                            vm.errorMessage = "Resume upload failed: \(error.localizedDescription)"
                            resumeUploadState = nil
                        }
                    }
                }

                // ── Bio & Headline ───────────────────
                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                    Text(lz("bio_headline")).sectionHeader().padding(.leading, 4)
                    
                    TalentSourceTextField(
                        icon: "text.quote",
                        placeholder: lz("headline_placeholder"),
                        text: $vm.profile.headline
                    )
                    
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                        Label("Bio", systemImage: "text.alignleft")
                            .font(TSTheme.Font.callout)
                            .foregroundColor(TSTheme.textSecondary)
                        
                        TextEditor(text: $vm.profile.bio)
                            .frame(minHeight: 120)
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textPrimary)
                            .scrollContentBackground(.hidden)
                            .padding(TSTheme.Spacing.sm)
                            .background(TSTheme.surfaceSecondary)
                            .cornerRadius(TSTheme.Radius.sm)
                    }
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                }
                
                Spacer().frame(height: 100)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.top, TSTheme.Spacing.lg)
        }
    }
    
    @ViewBuilder
    private func uploadBlock(title: String, subtitle: String, icon: String, isPremium: Bool, hasContent: Bool, locked: Bool, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            VStack(spacing: TSTheme.Spacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                        .strokeBorder(
                            hasContent ? TSTheme.success : (locked ? TSTheme.border.opacity(0.4) : TSTheme.border),
                            style: StrokeStyle(lineWidth: 1.5, dash: hasContent ? [] : [8])
                        )
                        .frame(height: 110)
                        .background(
                            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                .fill(locked ? TSTheme.surfaceSecondary.opacity(0.5) : TSTheme.surfacePrimary)
                        )

                    VStack(spacing: 6) {
                        Image(systemName: locked ? "lock.fill" : (hasContent ? "checkmark.circle.fill" : icon))
                            .font(.system(size: 28))
                            .foregroundColor(locked ? TSTheme.textTertiary.opacity(0.4) : (hasContent ? TSTheme.success : TSTheme.textTertiary))
                        Text(title).font(TSTheme.Font.headline)
                            .foregroundColor(locked ? TSTheme.textTertiary : TSTheme.textPrimary)
                        Text(subtitle).font(TSTheme.Font.micro)
                            .foregroundColor(TSTheme.textTertiary)
                    }

                    if isPremium && locked {
                        VStack {
                            HStack {
                                Spacer()
                                Text(lz("pro_tier")).font(.system(size: 9, weight: .black)).foregroundColor(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(TSTheme.accent).cornerRadius(TSTheme.Radius.full)
                                    .padding(8)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaPaywall) {
            TalentMediaPaywallSheet(isPresented: $showMediaPaywall)
        }
    }
}

// MARK: - Reel URL Input Sheet

struct ReelURLInputSheet: View {
    let initialURL: String
    let onSave: (String) -> Void
    @State private var urlText  = ""
    @State private var error: String? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: TSTheme.Spacing.xl) {
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                        Text("Demo Reel URL")
                            .font(TSTheme.Font.headline)
                            .foregroundColor(TSTheme.textPrimary)
                        Text("Paste a YouTube, Vimeo, or Google Drive link")
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)

                        TalentSourceTextField(
                            icon: "link",
                            placeholder: "https://",
                            text: $urlText,
                            keyboardType: .URL
                        )
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                        if let err = error {
                            Text(err)
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.danger)
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl)
                    .padding(.top, TSTheme.Spacing.xl)

                    Button {
                        do {
                            let validated = try MediaUploadService.shared.validateReelURL(urlText)
                            onSave(validated)
                        } catch {
                            self.error = error.localizedDescription
                        }
                    } label: {
                        Text("Save Reel Link").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .padding(.horizontal, TSTheme.Spacing.xl)

                    if !initialURL.isEmpty {
                        Button(role: .destructive) {
                            onSave("")   // empty = clear
                        } label: {
                            Text("Remove Reel")
                                .font(TSTheme.Font.body)
                                .foregroundColor(TSTheme.danger)
                        }
                    }

                    Spacer()
                }
            }
            .navigationTitle("Demo Reel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(TSTheme.textSecondary)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { urlText = initialURL }
    }
}

// ═══════════════════════════════════════════════════════
// MARK: - Step 4: Reality Show Genre Preferences
// ═══════════════════════════════════════════════════════

struct StepProjectTypesView: View {
    @ObservedObject var vm: OnboardingViewModel

    let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {
                Spacer().frame(height: TSTheme.Spacing.xl)

                VStack(spacing: TSTheme.Spacing.sm) {
                    Text(lz("what_shows"))
                        .font(TSTheme.Font.title2)
                        .foregroundColor(TSTheme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(lz("genre_interest_desc"))
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, TSTheme.Spacing.xl)
                }

                LazyVGrid(columns: columns, spacing: TSTheme.Spacing.md) {
                    ForEach(RealityShowGenre.allCases) { genre in
                        let isSelected = vm.profile.preferredGenres.contains(genre)
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                if isSelected {
                                    vm.profile.preferredGenres.removeAll { $0 == genre }
                                } else {
                                    vm.profile.preferredGenres.append(genre)
                                }
                            }
                        } label: {
                            VStack(spacing: TSTheme.Spacing.sm) {
                                Image(systemName: genre.icon)
                                    .font(.system(size: 26))
                                    .foregroundColor(isSelected ? genre.color : TSTheme.textTertiary)
                                Text(genre.shortName)
                                    .font(TSTheme.Font.callout)
                                    .foregroundColor(isSelected ? TSTheme.textPrimary : TSTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, TSTheme.Spacing.lg)
                            .background(isSelected ? genre.color.opacity(0.12) : TSTheme.surfacePrimary)
                            .cornerRadius(TSTheme.Radius.lg)
                            .overlay(
                                RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                    .stroke(isSelected ? genre.color : TSTheme.border,
                                            lineWidth: isSelected ? 1.5 : 0.5)
                            )
                        }
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.lg)

                if vm.profile.preferredGenres.isEmpty {
                    Text(lz("select_at_least_one"))
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.warning)
                }

                Spacer().frame(height: 100)
            }
        }
    }
}

// ═══════════════════════════════════════════════════════
// MARK: - Step 5 (was 6): Review & Submit
// ═══════════════════════════════════════════════════════

struct StepReviewView: View {
    @ObservedObject var vm: OnboardingViewModel
    
    var body: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.xl) {
                
                // ── Completion Ring ──────────────────
                ZStack {
                    Circle()
                        .stroke(TSTheme.surfaceTertiary, lineWidth: 8)
                        .frame(width: 100, height: 100)
                    
                    Circle()
                        .trim(from: 0, to: vm.profile.profileCompletionPercentage)
                        .stroke(TSTheme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .frame(width: 100, height: 100)
                        .rotationEffect(.degrees(-90))
                    
                    Text("\(Int(vm.profile.profileCompletionPercentage * 100))%")
                        .font(TSTheme.Font.title2)
                        .foregroundColor(TSTheme.textPrimary)
                }
                .padding(.top, TSTheme.Spacing.xl)
                
                Text(lz("profile_completion"))
                    .font(TSTheme.Font.callout)
                    .foregroundColor(TSTheme.textSecondary)
                
                // ── Summary Cards ────────────────────
                reviewCard("Identity", icon: "person.fill") {
                    reviewLine("Name", vm.profile.fullName)
                    reviewLine("Age", "\(vm.profile.age)")
                    reviewLine("Gender", vm.profile.gender.rawValue)
                    reviewLine("Location", "\(vm.profile.cityOfResidence), \(vm.profile.stateOrCountry)")
                }
                
                reviewCard("Physical", icon: "figure.stand") {
                    reviewLine("Height", vm.profile.heightFormatted)
                    reviewLine("Weight", "\(String(format: "%.0f", vm.profile.weightKg)) kg")
                    reviewLine("Body Type", vm.profile.bodyType.rawValue)
                    reviewLine("Eyes / Hair", "\(vm.profile.eyeColor.rawValue.capitalized) / \(vm.profile.hairColor.rawValue.capitalized)")
                }
                
                reviewCard("Professional", icon: "briefcase.fill") {
                    reviewLine("Union", vm.profile.unionStatus.rawValue)
                    reviewLine("Country", CountryEntry.find(code: vm.profile.countryCode)?.name ?? "—")
                    reviewLine("Availability", vm.profile.availability.rawValue)
                }
                
                reviewCard("Content", icon: "play.rectangle.fill") {
                    reviewLine("Languages", "\(vm.profile.languages.count)")
                    reviewLine("Skills", "\(vm.profile.skills.count)")
                    reviewLine("Work History", "\(vm.profile.workHistory.count) entries")
                    reviewLine("Bio", vm.profile.bio.isEmpty ? "Not set" : "✓ Written")
                }
                
                Spacer().frame(height: 120)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
        }
    }
    
    @ViewBuilder
    private func reviewCard<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Label(title, systemImage: icon)
                .font(TSTheme.Font.headline)
                .foregroundColor(TSTheme.accent)
            
            content()
        }
        .padding(TSTheme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .castHubCard()
    }
    
    @ViewBuilder
    private func reviewLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textTertiary)
                .frame(width: 90, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textPrimary)
                .lineLimit(1)
            Spacer()
        }
    }
}

// MARK: - Visa Entry Row (US / EU)
struct VisaEntryRow: View {
    let label: String
    let icon: String
    @Binding var entry: VisaEntry?

    private var usTypes: [String] { ["O-1 Visa", "H-1B Visa", "Green Card", "Work Permit"] }
    private var euTypes: [String] { ["Schengen Visa", "EU Work Permit", "UK Visa", "Residence Permit"] }
    private var availableTypes: [String] { label.contains("US") ? usTypes : euTypes }

    private var hasVisa: Binding<Bool> {
        Binding(
            get: { entry != nil },
            set: { if $0 { entry = VisaEntry(type: availableTypes[0]) } else { entry = nil } }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Toggle(isOn: hasVisa) {
                HStack(spacing: 8) {
                    Text(icon).font(.title3)
                    Text(label)
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.textSecondary)
                }
            }
            .tint(TSTheme.accent)
            .padding(TSTheme.Spacing.lg)
            .background(TSTheme.surfacePrimary)
            .cornerRadius(entry != nil ? TSTheme.Radius.sm : TSTheme.Radius.md)

            if entry != nil {
                VStack(spacing: TSTheme.Spacing.sm) {
                    // Visa type picker
                    Picker("Type", selection: Binding(
                        get: { entry?.type ?? availableTypes[0] },
                        set: { entry?.type = $0 }
                    )) {
                        ForEach(availableTypes, id: \.self) { t in Text(t).tag(t) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, TSTheme.Spacing.lg)

                    Divider().background(TSTheme.border.opacity(0.5))
                    
                    // Expiry date
                    HStack {
                        Text(lz("expiry_optional"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)
                        Spacer()
                        DatePicker("", selection: Binding(
                            get: { entry?.expiryDate ?? Date() },
                            set: { entry?.expiryDate = $0 }
                        ), displayedComponents: .date)
                        .tint(TSTheme.accent)
                        .labelsHidden()
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.bottom, TSTheme.Spacing.md)
                }
                .background(TSTheme.surfacePrimary.opacity(0.7))
                .cornerRadius(TSTheme.Radius.md)
            }
        }
    }
}


// MARK: - Media Upgrade Card
struct MediaUpgradeCard: View {
    @Binding var showPaywall: Bool
    var body: some View {
        Button { showPaywall = true } label: {
            HStack(spacing: TSTheme.Spacing.md) {
                ZStack {
                    Circle().fill(TSTheme.accent.opacity(0.12)).frame(width: 44, height: 44)
                    Image(systemName: "photo.stack.fill").foregroundStyle(TSTheme.accentGradient)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(lz("unlock_media")).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                    Text(lz("stand_out")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundColor(TSTheme.textTertiary)
            }
            .padding(TSTheme.Spacing.lg)
            .background(
                LinearGradient(colors: [TSTheme.accent.opacity(0.08), TSTheme.surfacePrimary], startPoint: .leading, endPoint: .trailing)
            )
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg).stroke(TSTheme.accent.opacity(0.2), lineWidth: 1))
        }
    }
}

// MARK: - Talent Media Paywall Sheet
struct TalentMediaPaywallSheet: View {
    @Binding var isPresented: Bool
    @StateObject private var payment = PaymentService.shared
    @State private var purchasing = false

    private let features: [(String, String, Bool)] = [
        ("Profile Photo", "person.circle.fill", false),
        ("Resume / CV upload", "doc.text.fill", false),
        ("Up to 6 headshots", "photo.on.rectangle.angled", true),
        ("Self-tape video (60-90 sec)", "video.fill", true),
        ("\"Why Me?\" pitch video", "person.wave.2.fill", true),
        ("Demo reel link", "film.fill", true),
        ("Appear higher in searches", "arrow.up.circle.fill", true),
        ("Cancel anytime", "checkmark.seal.fill", true),
    ]

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Hero
                        VStack(spacing: TSTheme.Spacing.sm) {
                            ZStack {
                                Circle().fill(TSTheme.accent.opacity(0.1)).frame(width: 90, height: 90)
                                Image(systemName: "photo.stack.fill").font(.system(size: 40)).foregroundStyle(TSTheme.accentGradient)
                            }
                            Text(lz("media_uploads")).font(TSTheme.Font.title).foregroundColor(TSTheme.textPrimary)
                            VStack(spacing: 2) {
                                Text(PurchaseManager.shared.priceString(for: TSProductID.premiumMonthly))
                                    .font(.system(size: 42, weight: .black)).foregroundColor(TSTheme.accent)
                                Text(lz("per_month"))
                                    .font(.system(size: 18, weight: .regular)).foregroundColor(TSTheme.textSecondary)
                            }
                            Text(lz("stand_out")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        }
                        .padding(.top, TSTheme.Spacing.xl)

                        // Feature list
                        VStack(spacing: 0) {
                            ForEach(features, id: \.0) { feat in
                                HStack(spacing: TSTheme.Spacing.md) {
                                    Image(systemName: feat.1).font(.system(size: 15)).foregroundColor(feat.2 ? TSTheme.accent : TSTheme.success).frame(width: 22)
                                    Text(feat.0).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                                    Spacer()
                                    if feat.2 {
                                        Text(lz("pro_tier")).font(.system(size: 9, weight: .black)).foregroundColor(.white)
                                            .padding(.horizontal, 6).padding(.vertical, 3)
                                            .background(TSTheme.accent).cornerRadius(TSTheme.Radius.full)
                                    } else {
                                        Text(lz("free_tier")).font(.system(size: 9, weight: .black)).foregroundColor(.white)
                                            .padding(.horizontal, 6).padding(.vertical, 3)
                                            .background(TSTheme.success).cornerRadius(TSTheme.Radius.full)
                                    }
                                }
                                .padding(.horizontal, TSTheme.Spacing.lg).padding(.vertical, 12)
                                Divider().background(TSTheme.border.opacity(0.5)).padding(.leading, TSTheme.Spacing.lg)
                            }
                        }
                        .background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
                        .padding(.horizontal, TSTheme.Spacing.lg)

                        // CTA
                        VStack(spacing: TSTheme.Spacing.sm) {
                            Button {
                                purchasing = true
                                Task {
                                    let success = await payment.purchase(TSProductID.premiumMonthly)
                                    purchasing = false
                                    if success { isPresented = false }
                                }
                            } label: {
                                Group {
                                    if purchasing { ProgressView().tint(.white) }
                                    else {
                                        HStack(spacing: 8) {
                                            Image(systemName: "photo.stack.fill")
                                            Text(lz("unlock_099")).fontWeight(.semibold)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity).frame(height: 52)
                            }
                            .buttonStyle(GlowButtonStyle())
                            Button { Task { await payment.restorePurchases() } } label: {
                                Text(lz("restore_purchases")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.lg)

                        Text(lz("cancel_anytime"))
                            .font(.system(size: 11)).foregroundColor(TSTheme.textTertiary)
                            .multilineTextAlignment(.center).padding(.horizontal, TSTheme.Spacing.xl)
                        Spacer().frame(height: 20)
                    }
                }
            }
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isPresented = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary).font(.system(size: 20))
                    }
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}

// MARK: - Work History Card
struct WorkHistoryCard: View {
    let work: WorkHistoryEntry

    var body: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            // Role icon
            ZStack {
                Circle()
                    .fill(TSTheme.accent.opacity(0.12))
                    .frame(width: 44, height: 44)
                Image(systemName: work.participationRole.icon)
                    .font(.system(size: 18))
                    .foregroundColor(TSTheme.accent)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(work.showName)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    if work.isFeatured {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundColor(TSTheme.accent)
                    }
                }
                HStack(spacing: 6) {
                    Text(work.participationRole.localizedName)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.accent)
                    Text("·")
                        .foregroundColor(TSTheme.textTertiary)
                    Text(work.network.rawValue)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                    if !work.season.isEmpty {
                        Text("·")
                            .foregroundColor(TSTheme.textTertiary)
                        Text(work.season)
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)
                    }
                }
                if !work.achievement.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 9))
                            .foregroundColor(TSTheme.warning)
                        Text(work.achievement)
                            .font(TSTheme.Font.micro)
                            .foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
            Spacer()
            Text(String(work.year))
                .font(TSTheme.Font.micro)
                .foregroundColor(TSTheme.textTertiary)
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
    }
}
