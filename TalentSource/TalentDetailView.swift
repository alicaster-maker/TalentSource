// TalentDetailView.swift
// TalentSource
// The Slide-Over Detail View — Full Professional Talent Card

import SwiftUI
import AVKit
import FirebaseFirestore

struct TalentDetailView: View {
    
    let talent: TalentProfile
    var isShortlisted: Bool
    var onToggleShortlist: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: DetailTab = .overview
    @State private var showVideoPlayer: Bool = false
    @State private var showSelfTapePlayer: Bool = false
    @State private var showSelfTapeViewers: Bool = false
    @State private var showMessageCompose: Bool = false
    @State private var showPaywall = false
    @EnvironmentObject private var payment: PaymentService
    @EnvironmentObject private var authVM: AuthViewModel
    
    enum DetailTab: String, CaseIterable {
        case overview  = "Overview"
        case physical  = "Physical"
        case career    = "Career"
        case media     = "Media"
    }

    // Age display: exact or range based on privacy setting
    private var ageDisplayString: String {
        let exactAge = talent.age
        // Default to range display for other users' profiles
        let lowerBound = (exactAge / 5) * 5
        let upperBound = lowerBound + 5
        return "\(lowerBound)-\(upperBound)"
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if payment.hasProducerPro {
                    fullDetailView
                } else {
                    limitedDetailView
                }
            }
        }
        .task { await recordProfileView() }
    }

    /// Record a profile view in Firestore when a producer views a talent
    private func recordProfileView() async {
        guard authVM.currentUserType == .producer,
              let viewerId = FirebaseService.shared.currentUserID,
              !talent.id.isEmpty, talent.id != viewerId else { return }
        // Fetch producer info for the viewer entry
        let profile = await FirebaseService.shared.fetchProducerProfile()
        let viewerName = profile?.fullName ?? "Producer"
        let viewerCompany = profile?.company ?? ""
        let db = FirebaseFirestore.Firestore.firestore()
        let ref = db.collection("users").document(talent.id)
            .collection("profileViewers").document(viewerId)
        do {
            try await ref.setData([
                "viewerId": viewerId,
                "viewerName": viewerName,
                "viewerType": "producer",
                "viewerCompany": viewerCompany,
                "viewedAt": FirebaseFirestore.FieldValue.serverTimestamp()
            ], merge: true)
            // Track daily analytics + legacy counters
            AnalyticsService.shared.trackProfileViewWithLegacy(talentID: talent.id)
        } catch {
            print("⚠️ [ProfileView] Write failed: \(error.localizedDescription)")
        }
    }

    private var fullScrollContent: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        // ── Hero Header ──────────────
                        heroHeader
                        
                        // ── Tab Selector ─────────────
                        tabSelector
                        
                        // ── Tab Content ──────────────
                        tabContent
                            .padding(.horizontal, TSTheme.Spacing.xl)
                            .padding(.bottom, 120)
                    }
                }
                
                // ── Bottom Action Bar ────────────────
                VStack {
                    Spacer()
                    bottomActionBar
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.ultraThinMaterial)
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: TSTheme.Spacing.md) {
                        Button {
                            onToggleShortlist()
                        } label: {
                            Image(systemName: isShortlisted ? "heart.fill" : "heart")
                                .foregroundColor(isShortlisted ? TSTheme.danger : TSTheme.textSecondary)
                        }
                        
                        ShareLink(item: "Check out \(talent.fullName) on TalentSource!") {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundColor(TSTheme.textSecondary)
                        }
                    }
                }
            }
    }
    
    // ═══════════════════════════════════════════════════
    // MARK: - Hero Header
    // ═══════════════════════════════════════════════════
    
    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            // Background gradient
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            talent.primaryArchetype?.color.opacity(0.4) ?? TSTheme.accent.opacity(0.3),
                            TSTheme.background
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(height: 300)

            // Profil fotoğrafı (Pro ise gerçek foto, değilse büyük initials)
            if payment.hasProducerPro, let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 300)
                            .clipped()
                            .overlay(
                                LinearGradient(
                                    colors: [Color.clear, TSTheme.background],
                                    startPoint: .center,
                                    endPoint: .bottom
                                )
                            )
                    default:
                        initialsBackground
                    }
                }
                .frame(height: 300)
            } else {
                initialsBackground
            }
            
            // Gradient overlay
            TSTheme.heroGradient
                .frame(height: 200)
                .offset(y: 50)
            
            // Info overlay
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                // Fame badge
                HStack(spacing: 6) {
                    Image(systemName: talent.fameTier.icon)
                        .font(.system(size: 12))
                    Text(talent.fameTier.rawValue)
                        .font(TSTheme.Font.captionBold)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(talent.fameTier.color)
                .cornerRadius(TSTheme.Radius.full)
                
                // Name
                HStack(spacing: TSTheme.Spacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(talent.fullName)
                            .font(TSTheme.Font.largeTitle)
                            .foregroundColor(TSTheme.textPrimary)
                        if let stageName = talent.stageName, !stageName.isEmpty {
                            Text("\(stageName)")
                                .font(TSTheme.Font.callout)
                                .foregroundColor(TSTheme.accent)
                                .italic()
                        }
                    }
                    
                    if talent.isVerified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 20))
                            .foregroundColor(TSTheme.success)
                    }
                    
                    // Availability dot
                    HStack(spacing: 4) {
                        Circle()
                            .fill(talent.availability.color)
                            .frame(width: 8, height: 8)
                        Text(talent.availability.rawValue)
                            .font(TSTheme.Font.micro)
                            .foregroundColor(talent.availability.color)
                    }
                }
                
                // Headline
                Text(talent.headline)
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                
                // Quick stats row
                HStack(spacing: TSTheme.Spacing.lg) {
                    quickStat(icon: "person.fill", label: ageDisplayString)
                    quickStat(icon: "ruler.fill", label: talent.heightFormatted)
                    quickStat(icon: "globe", label: talent.nationality)
                    if talent.socialStats.totalFollowers > 0 {
                        quickStat(icon: "person.2.fill", label: talent.socialStats.totalFollowersFormatted)
                    }
                }
                
                // Archetypes
                HStack(spacing: 6) {
                    ForEach(talent.archetypes) { archetype in
                        HStack(spacing: 4) {
                            Image(systemName: archetype.icon)
                                .font(.system(size: 10))
                            Text(archetype.rawValue)
                                .font(TSTheme.Font.caption)
                        }
                        .foregroundColor(archetype.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(archetype.color.opacity(0.15))
                        .cornerRadius(TSTheme.Radius.full)
                    }
                }
            }
            .padding(TSTheme.Spacing.xl)
        }
    }

    private var initialsBackground: some View {
        ZStack {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            talent.primaryArchetype?.color.opacity(0.4) ?? TSTheme.accent.opacity(0.3),
                            TSTheme.background
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(String(talent.firstName.prefix(1)) + String(talent.lastName.prefix(1)))
                .font(.system(size: 80, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.1))
        }
        .frame(height: 300)
    }

    // ═══════════════════════════════════════════════════
    // MARK: - Tab Selector
    // ═══════════════════════════════════════════════════
    
    private var tabSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: TSTheme.Spacing.xs) {
                ForEach(DetailTab.allCases, id: \.self) { tab in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedTab = tab
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(TSTheme.Font.callout)
                            .foregroundColor(selectedTab == tab ? TSTheme.accent : TSTheme.textTertiary)
                            .padding(.horizontal, TSTheme.Spacing.lg)
                            .padding(.vertical, TSTheme.Spacing.sm)
                            .background(
                                selectedTab == tab
                                    ? TSTheme.accent.opacity(0.1)
                                    : Color.clear
                            )
                            .cornerRadius(TSTheme.Radius.full)
                    }
                }
            }
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.vertical, TSTheme.Spacing.md)
        }
        .background(TSTheme.surfacePrimary.opacity(0.5))
    }
    
    // ═══════════════════════════════════════════════════
    // MARK: - Tab Content
    // ═══════════════════════════════════════════════════
    
    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .overview:  overviewTab
        case .physical:  physicalTab
        case .career:    careerTab
        case .media:     mediaTab
        }
    }
    
    // ── Overview Tab ────────────────────────────────
    private var overviewTab: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            // Bio
            if !talent.bio.isEmpty {
                detailSection("About", icon: "text.alignleft") {
                    Text(talent.bio)
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.textSecondary)
                        .lineSpacing(4)
                }
            }
            
            // Languages
            if !talent.languages.isEmpty {
                detailSection("Languages", icon: "globe") {
                    ForEach(talent.languages) { lang in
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
                                .padding(.vertical, 3)
                                .background(TSTheme.accent.opacity(0.12))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                }
            }
            
            // Skills
            if !talent.skills.isEmpty {
                detailSection("Skills", icon: "star.fill") {
                    ForEach(talent.skills) { skill in
                        HStack {
                            Image(systemName: skill.category.icon)
                                .foregroundColor(TSTheme.accent)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(skill.name)
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textPrimary)
                                Text(skill.category.rawValue)
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textTertiary)
                            }
                            Spacer()
                            Text("\(skill.yearsOfExperience) yrs")
                                .font(TSTheme.Font.mono)
                                .foregroundColor(TSTheme.textSecondary)
                        }
                    }
                }
            }
            
            // Social
            detailSection("Social Presence", icon: "at") {
                socialRow("Instagram", handle: talent.socialStats.instagramHandle, count: talent.socialStats.instagramFollowers)
                socialRow("TikTok", handle: talent.socialStats.tiktokHandle, count: talent.socialStats.tiktokFollowers)
                socialRow("YouTube", handle: talent.socialStats.youtubeHandle, count: talent.socialStats.youtubeSubscribers)
                socialRow("Twitter", handle: talent.socialStats.twitterHandle, count: talent.socialStats.twitterFollowers)
                
                HStack {
                    Text(lz("total_reach"))
                        .font(TSTheme.Font.callout)
                        .foregroundColor(TSTheme.textSecondary)
                    Spacer()
                    Text(talent.socialStats.totalFollowersFormatted)
                        .font(TSTheme.Font.title2)
                        .foregroundColor(TSTheme.accent)
                }
                .padding(.top, TSTheme.Spacing.sm)
            }
        }
        .padding(.top, TSTheme.Spacing.lg)
    }
    
    // ── Physical Tab ────────────────────────────────
    private var physicalTab: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            detailSection("Body Measurements", icon: "figure.stand") {
                detailRow("Height", talent.heightFormatted)
                detailRow("Weight", "\(String(format: "%.0f", talent.weightKg)) kg")
                detailRow("Body Type", talent.bodyType.rawValue)
                detailRow("Eye Color", talent.eyeColor.rawValue.capitalized)
                detailRow("Hair Color", talent.hairColor.rawValue.capitalized)
                if !talent.shoeSize.isEmpty { detailRow("Shoe Size", talent.shoeSize) }
                if !talent.chestSize.isEmpty { detailRow("Chest", talent.chestSize) }
                if !talent.waistSize.isEmpty { detailRow("Waist", talent.waistSize) }
            }
            
            if talent.tattoos != nil || talent.piercings != nil || talent.distinguishingFeatures != nil {
                detailSection("Distinguishing Features", icon: "sparkles") {
                    if let tattoos = talent.tattoos { detailRow("Tattoos", tattoos) }
                    if let piercings = talent.piercings { detailRow("Piercings", piercings) }
                    if let features = talent.distinguishingFeatures { detailRow("Features", features) }
                }
            }
            
            detailSection("Travel & Visa", icon: "passport.fill") {
                if let country = CountryEntry.find(code: talent.countryCode) {
                    detailRow("Citizenship", "\(country.flag) \(country.name)")
                }
                if let us = talent.usVisa {
                    detailRow("US Visa", "🇺🇸 \(us.type)")
                }
                if let eu = talent.europeanVisa {
                    detailRow("EU Visa", "🇪🇺 \(eu.type)")
                }
                detailRow("Willing to Relocate", talent.willingToRelocate ? "Yes" : "No")
                detailRow("Willing to Travel", talent.willingToTravel ? "Yes" : "No")
                detailRow("Driver's License", talent.driversLicense ? "Yes" : "No")
            }
            
            detailSection("Medical & Comfort", icon: "cross.case.fill") {
                if !talent.medicalNotes.allergies.isEmpty {
                    detailRow("Allergies", talent.medicalNotes.allergies.joined(separator: ", "))
                }
                if !talent.medicalNotes.phobias.isEmpty {
                    detailRow("Phobias", talent.medicalNotes.phobias.joined(separator: ", "))
                }
                comfortRow("Swimming", talent.medicalNotes.canSwim)
                comfortRow("Heights", talent.medicalNotes.comfortWithHeights)
                comfortRow("Animals", talent.medicalNotes.comfortWithAnimals)
                comfortRow("Firearms (Props)", talent.medicalNotes.comfortWithFirearms)
            }
        }
        .padding(.top, TSTheme.Spacing.lg)
    }
    
    // ── Career Tab ──────────────────────────────────
    private var careerTab: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            detailSection("Professional Status", icon: "briefcase.fill") {
                detailRow("Union", talent.unionStatus.rawValue)
                if let agency = talent.agencyName { detailRow("Agency", agency) }
                if let manager = talent.managerName { detailRow("Manager", manager) }
                if let rate = talent.dayRate { detailRow("Day Rate", "$\(Int(rate))") }
                if let weekly = talent.weeklyRate { detailRow("Weekly Rate", "$\(Int(weekly))") }
            }
            
            if !talent.workHistory.isEmpty {
                detailSection(lz("section_work_history"), icon: "tv.fill") {
                    ForEach(talent.workHistory) { work in
                        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                            HStack(spacing: TSTheme.Spacing.md) {
                                // Role icon
                                ZStack {
                                    Circle()
                                        .fill(TSTheme.accent.opacity(0.12))
                                        .frame(width: 40, height: 40)
                                    Image(systemName: work.participationRole.icon)
                                        .font(.system(size: 16))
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
                                    // Role + Network
                                    HStack(spacing: 6) {
                                        Text(work.participationRole.localizedName)
                                            .font(TSTheme.Font.micro)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 7).padding(.vertical, 2)
                                            .background(TSTheme.accent)
                                            .cornerRadius(TSTheme.Radius.full)
                                        Text(work.network.rawValue)
                                            .font(TSTheme.Font.caption)
                                            .foregroundColor(TSTheme.textSecondary)
                                        if !work.season.isEmpty {
                                            Text("· \(work.season)")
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
                                                .font(TSTheme.Font.caption)
                                                .foregroundColor(TSTheme.textSecondary)
                                        }
                                    }
                                }
                                Spacer()
                                Text(String(work.year))
                                    .font(TSTheme.Font.mono)
                                    .foregroundColor(TSTheme.textTertiary)
                            }

                            if work.id != talent.workHistory.last?.id {
                                Divider()
                                    .background(TSTheme.divider)
                                    .padding(.vertical, TSTheme.Spacing.xs)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, TSTheme.Spacing.lg)
    }
    
    // ── Media Tab ────────────────────────────────────
    private var mediaTab: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            // ── Self Tape (new story system) ───────────────
            Button {
                if talent.selfTapeVideoURL != nil { showSelfTapePlayer = true }
            } label: {
                HStack(spacing: 14) {
                    SelfTapeStoryRing(
                        talent: talent,
                        size: 56,
                        hasVideo: talent.selfTapeVideoURL != nil,
                        ringWidth: 3
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(lz("self_tape_nav_title"))
                            .font(TSTheme.Font.headline)
                            .foregroundColor(TSTheme.textPrimary)
                        Text(talent.selfTapeVideoURL != nil
                             ? lz("self_tape_uploaded")
                             : lz("self_tape_desc_short"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(talent.selfTapeVideoURL != nil ? TSTheme.success : TSTheme.textTertiary)
                        if let date = talent.selfTapeUploadedAt {
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .font(TSTheme.Font.micro)
                                .foregroundColor(TSTheme.textTertiary)
                        }
                    }
                    Spacer()
                    if talent.selfTapeVideoURL != nil {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(TSTheme.accent)
                    }
                }
                .padding(TSTheme.Spacing.md)
                .background(talent.selfTapeVideoURL != nil
                             ? TSTheme.accent.opacity(0.07)
                             : TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.lg)
                .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                    .stroke(talent.selfTapeVideoURL != nil
                            ? TSTheme.accent.opacity(0.2)
                            : TSTheme.border, lineWidth: 0.5))
            }
            .disabled(talent.selfTapeVideoURL == nil)
            .fullScreenCover(isPresented: $showSelfTapePlayer) {
                if let url = talent.selfTapeVideoURL {
                    SelfTapePlayerView(videoURL: url, talent: talent)
                }
            }

            // Demo Reel (kept as legacy)
            mediaBlock(
                title: "Demo Reel",
                icon: "film.fill",
                subtitle: "Best work compilation",
                hasContent: talent.reelURL != nil
            )
            
            // Headshots placeholder
            detailSection("Headshots", icon: "photo.on.rectangle.angled") {
                if talent.headshotURLs.isEmpty {
                    Text(lz("no_headshots"))
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.textTertiary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 8) {
                        ForEach(talent.headshotURLs, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: TSTheme.Radius.sm)
                                .fill(TSTheme.surfaceSecondary)
                                .aspectRatio(3/4, contentMode: .fit)
                                .overlay(
                                    Image(systemName: "photo")
                                        .foregroundColor(TSTheme.textTertiary)
                                )
                        }
                    }
                }
            }
        }
        .padding(.top, TSTheme.Spacing.lg)
    }
    
    // ═══════════════════════════════════════════════════
    // MARK: - Bottom Action Bar
    // ═══════════════════════════════════════════════════
    
    private var bottomActionBar: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            // Rate display
            if let rate = talent.dayRate {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lz("day_rate"))
                        .font(TSTheme.Font.micro)
                        .foregroundColor(TSTheme.textTertiary)
                    Text("$\(Int(rate))")
                        .font(TSTheme.Font.title2)
                        .foregroundColor(TSTheme.textPrimary)
                }
            }
            
            Spacer()
            
            // Shortlist button
            Button {
                onToggleShortlist()
            } label: {
                Image(systemName: isShortlisted ? "heart.fill" : "heart")
                    .font(.system(size: 20))
                    .foregroundColor(isShortlisted ? TSTheme.danger : TSTheme.textSecondary)
                    .frame(width: 48, height: 48)
                    .background(TSTheme.surfaceSecondary)
                    .cornerRadius(TSTheme.Radius.md)
            }
            
            // Message button
            Button {
                showMessageCompose = true
            } label: {
                HStack {
                    Image(systemName: "bubble.left.fill")
                    Text(lz("messages"))
                }
            }
            .buttonStyle(GlowButtonStyle())
        }
        .padding(TSTheme.Spacing.xl)
        .background(
            TSTheme.surfacePrimary
                .shadow(color: .black.opacity(0.4), radius: 20, y: -5)
        )
        .sheet(isPresented: $showMessageCompose) {
            QuickMessageSheet(talent: talent)
        }
    }

    // Full detail = existing scroll content
    private var fullDetailView: some View {
        fullScrollContent
    }

    // Limited view — free producer sees only basics
    private var limitedDetailView: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: TSTheme.Spacing.xl) {
                    // Basic info only
                    VStack(spacing: TSTheme.Spacing.md) {
                        Circle().fill(TSTheme.surfaceSecondary).frame(width: 90, height: 90)
                            .overlay(Image(systemName: "person.fill").font(.system(size: 40)).foregroundColor(TSTheme.textTertiary))
                        Text(talent.fullName).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                        if let stageName = talent.stageName, !stageName.isEmpty {
                            Text("\(stageName)")
                                .font(TSTheme.Font.callout)
                                .foregroundColor(TSTheme.accent)
                                .italic()
                        }
                        if let country = CountryEntry.find(code: talent.countryCode) {
                            Text("\(country.flag) \(country.name)").font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        }
                        HStack(spacing: 8) {
                            Circle().fill(talent.availability.color).frame(width: 7, height: 7)
                            Text(talent.availability.rawValue).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                        }
                    }
                    .padding(.top, TSTheme.Spacing.xl)

                    // Languages
                    if !talent.languages.isEmpty {
                        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                            Text(lz("section_languages")).sectionHeader()
                            ChipGrid {
                                ForEach(talent.languages) { lang in
                                    Text("\(lang.language.flag) \(lang.language.rawValue)")
                                        .font(TSTheme.Font.caption)
                                        .foregroundColor(TSTheme.textSecondary)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(TSTheme.surfacePrimary)
                                        .cornerRadius(TSTheme.Radius.full)
                                }
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.lg)
                    }

                    // Lock overlay prompt
                    VStack(spacing: TSTheme.Spacing.md) {
                        Image(systemName: "lock.circle.fill").font(.system(size: 40)).foregroundColor(TSTheme.accent)
                        Text(lz("upgrade_see_profile")).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                        Text(lz("physical_details_locked"))
                            .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                            .multilineTextAlignment(.center).padding(.horizontal, TSTheme.Spacing.xl)
                        Button { showPaywall = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "crown.fill")
                                Text(lz("unlock_with_pro"))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                    }
                    .padding(TSTheme.Spacing.xl)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .padding(.horizontal, TSTheme.Spacing.lg)

                    Spacer().frame(height: 80)
                }
            }
        }
        .navigationTitle(talent.fullName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").foregroundColor(TSTheme.textSecondary)
                }
            }
        }
        .sheet(isPresented: $showPaywall) {
            ProducerProPaywallSheet(isPresented: $showPaywall)
        }
    }
    
    // ═══════════════════════════════════════════════════
    // MARK: - Helper Components
    // ═══════════════════════════════════════════════════
    
    @ViewBuilder
    private func detailSection<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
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
    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
            Spacer()
            Text(value)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textPrimary)
        }
    }
    
    @ViewBuilder
    private func comfortRow(_ label: String, _ isComfortable: Bool) -> some View {
        HStack {
            Text(label)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
            Spacer()
            Image(systemName: isComfortable ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(isComfortable ? TSTheme.success : TSTheme.danger)
        }
    }
    
    @ViewBuilder
    private func quickStat(icon: String, label: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text(label)
                .font(TSTheme.Font.caption)
        }
        .foregroundColor(TSTheme.textTertiary)
    }
    
    @ViewBuilder
    private func socialRow(_ platform: String, handle: String?, count: Int) -> some View {
        if let handle = handle, !handle.isEmpty {
            HStack {
                Text(platform)
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                Text(handle)
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textTertiary)
                Spacer()
                Text(formatNumber(count))
                    .font(TSTheme.Font.mono)
                    .foregroundColor(TSTheme.textPrimary)
            }
        }
    }
    
    @ViewBuilder
    private func mediaBlock(title: String, icon: String, subtitle: String, hasContent: Bool) -> some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                    .fill(TSTheme.surfaceSecondary)
                    .frame(height: 180)
                
                if hasContent {
                    VStack(spacing: TSTheme.Spacing.md) {
                        ZStack {
                            Circle()
                                .fill(TSTheme.accent.opacity(0.2))
                                .frame(width: 60, height: 60)
                            Image(systemName: "play.fill")
                                .font(.system(size: 24))
                                .foregroundColor(TSTheme.accent)
                        }
                        Text(title)
                            .font(TSTheme.Font.headline)
                            .foregroundColor(TSTheme.textPrimary)
                        Text(lz("tap_to_play"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)
                    }
                } else {
                    VStack(spacing: TSTheme.Spacing.sm) {
                        Image(systemName: icon)
                            .font(.system(size: 32))
                            .foregroundColor(TSTheme.textTertiary)
                        Text(lz("not_uploaded"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
            
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(TSTheme.Font.callout)
                        .foregroundColor(TSTheme.textPrimary)
                    Text(subtitle)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
                
                if hasContent {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(TSTheme.success)
                }
            }
            .padding(TSTheme.Spacing.md)
        }
        .castHubCard()
    }
    
    private func formatNumber(_ number: Int) -> String {
        if number >= 1_000_000 {
            return String(format: "%.1fM", Double(number) / 1_000_000)
        } else if number >= 1_000 {
            return String(format: "%.1fK", Double(number) / 1_000)
        }
        return "\(number)"
    }
}

// MARK: - Equatable conformance for WorkHistoryEntry comparison
extension WorkHistoryEntry: Equatable {
    static func == (lhs: WorkHistoryEntry, rhs: WorkHistoryEntry) -> Bool {
        lhs.id == rhs.id
    }
}
