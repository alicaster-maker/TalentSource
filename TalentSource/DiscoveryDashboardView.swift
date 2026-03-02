// DiscoveryDashboardView.swift
// TalentSource
// Producer Discovery Dashboard — Vertical Filter Sheet

import SwiftUI

struct DiscoveryDashboardView: View {
    
    @EnvironmentObject private var vm: DiscoveryViewModel
    @EnvironmentObject private var payment: PaymentService
    @State private var showFilterSheet = false
    @State private var showProPaywall = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    searchBar
                    // Show filter bar only if pro
                    if payment.hasProducerPro {
                        activeFilterBar
                    } else {
                        lockedFilterBar
                    }

                    // Trending stories strip
                    if !vm.filteredTalents.isEmpty {
                        TrendingStoriesStrip(
                            talents: vm.allTalents
                                .sorted { $0.profileViews > $1.profileViews }
                                .prefix(10)
                                .map { $0 },
                            showPhoto: payment.hasProducerPro,
                            onTap: { vm.selectTalent($0) }
                        )
                    }

                    resultsHeader
                    
                    if vm.isLoading {
                        Spacer()
                        ProgressView().tint(TSTheme.accent).scaleEffect(1.5)
                        Spacer()
                    } else if vm.filteredTalents.isEmpty {
                        emptyState
                    } else {
                        if vm.viewMode == .grid {
                            talentGrid
                        } else {
                            talentList
                        }
                    }
                }
            }
            .navigationTitle(lz("discover"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { filterButton }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: TSTheme.Spacing.md) {
                        Button {
                            withAnimation(.easeInOut) {
                                vm.viewMode = vm.viewMode == .grid ? .list : .grid
                            }
                        } label: {
                            Image(systemName: vm.viewMode == .grid ? "rectangle.grid.2x2.fill" : "list.bullet")
                                .foregroundColor(TSTheme.textSecondary)
                        }
                        Menu {
                            ForEach(SortOption.allCases) { option in
                                Button {
                                    vm.sortOption = option
                                    vm.applyFilters()
                                } label: {
                                    Label(option.rawValue, systemImage: option.icon)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down.circle")
                                .foregroundColor(TSTheme.textSecondary)
                        }
                    }
                }
            }
            .task { await vm.loadTalents() }
            .sheet(isPresented: $showFilterSheet) { FilterSheetView(vm: vm) }
            .sheet(isPresented: $showProPaywall) { ProducerProPaywallSheet(isPresented: $showProPaywall) }
            .sheet(isPresented: $vm.showTalentDetail) {
                if let talent = vm.selectedTalent {
                    TalentDetailView(
                        talent: talent,
                        isShortlisted: vm.isShortlisted(talent),
                        onToggleShortlist: { vm.toggleShortlist(for: talent) }
                    )
                }
            }
        }
    }
    
    // MARK: - Search Bar
    
    private var searchBar: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: "magnifyingglass").foregroundColor(TSTheme.textTertiary)
            TextField("", text: $vm.filters.searchText,
                      prompt: Text(lz("search_talents")).foregroundColor(TSTheme.textTertiary))
                .foregroundColor(TSTheme.textPrimary)
                .font(TSTheme.Font.body)
                .autocapitalization(.none)
                .onChange(of: vm.filters.searchText) { _, _ in vm.applyFilters() }
            if !vm.filters.searchText.isEmpty {
                Button {
                    vm.filters.searchText = ""
                    vm.applyFilters()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary)
                }
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.vertical, TSTheme.Spacing.sm)
    }
    
    // MARK: - Active Filter Bar
    
    private var activeFilterBar: some View {
        Group {
            if vm.filters.hasActiveFilters {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.sm) {
                        Button {
                            vm.clearFilters()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 10))
                                Text(lz("clear_all")).font(TSTheme.Font.micro)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(TSTheme.danger.opacity(0.15))
                            .foregroundColor(TSTheme.danger)
                            .cornerRadius(TSTheme.Radius.full)
                            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.full).stroke(TSTheme.danger.opacity(0.3), lineWidth: 0.5))
                        }
                        ForEach(Array(vm.filters.selectedFameTiers), id: \.self) { tier in
                            activeChip(label: tier.rawValue, color: tier.color) {
                                vm.filters.selectedFameTiers.remove(tier); vm.applyFilters()
                            }
                        }
                        ForEach(Array(vm.filters.selectedArchetypes)) { arch in
                            activeChip(label: arch.rawValue, color: arch.color) {
                                vm.filters.selectedArchetypes.remove(arch); vm.applyFilters()
                            }
                        }
                        ForEach(Array(vm.filters.selectedLanguages)) { lang in
                            activeChip(label: "\(lang.flag) \(lang.rawValue)") {
                                vm.filters.selectedLanguages.remove(lang); vm.applyFilters()
                            }
                        }
                        ForEach(Array(vm.filters.selectedGenres)) { genre in
                            activeChip(label: genre.shortName, color: genre.color) {
                                vm.filters.selectedGenres.remove(genre); vm.applyFilters()
                            }
                        }
                        if vm.filters.willingToTravelOnly {
                            activeChip(label: "✈ Willing to Travel", color: .cyan) {
                                vm.filters.willingToTravelOnly = false; vm.applyFilters()
                            }
                        }
                        if vm.filters.hasRealityExpOnly {
                            activeChip(label: "📺 Reality Exp.", color: .orange) {
                                vm.filters.hasRealityExpOnly = false; vm.applyFilters()
                            }
                        }
                        if vm.filters.verifiedOnly {
                            activeChip(label: "✓ Verified", color: TSTheme.success) {
                                vm.filters.verifiedOnly = false; vm.applyFilters()
                            }
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                }
                .padding(.vertical, TSTheme.Spacing.xs)
            }
        }
    }
    
    // MARK: - Results Header
    
    private var resultsHeader: some View {
        HStack {
            Text("\(vm.filteredTalents.count) talents")
                .font(TSTheme.Font.callout)
                .foregroundColor(TSTheme.textSecondary)
            Spacer()
            Text(vm.sortOption.rawValue)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textTertiary)
        }
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.vertical, TSTheme.Spacing.sm)
    }
    
    // MARK: - Filter Button
    
    private var filterButton: some View {
        Button {
            if payment.hasProducerPro {
                showFilterSheet = true
            } else {
                showProPaywall = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: payment.hasProducerPro ? "slider.horizontal.3" : "lock.fill")
                if !payment.hasProducerPro {
                    Text("Pro")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(TSTheme.accent)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                } else if vm.filters.activeFilterCount > 0 {
                    Text("\(vm.filters.activeFilterCount)")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(TSTheme.accent)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
            }
            .foregroundColor(payment.hasProducerPro
                ? (vm.filters.hasActiveFilters ? TSTheme.accent : TSTheme.textSecondary)
                : TSTheme.textTertiary)
        }
    }

    private var lockedFilterBar: some View {
        Button { showProPaywall = true } label: {
            HStack(spacing: TSTheme.Spacing.sm) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundColor(TSTheme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(lz("advanced_filters"))
                        .font(TSTheme.Font.captionBold).foregroundColor(TSTheme.textPrimary)
                    Text(lz("filter_desc"))
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
                Text(lz("unlock_pro"))
                    .font(TSTheme.Font.micro)
                    .foregroundColor(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(TSTheme.accent)
                    .cornerRadius(TSTheme.Radius.full)
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.vertical, TSTheme.Spacing.md)
            .background(TSTheme.surfacePrimary)
            .overlay(Rectangle().frame(height: 1).foregroundColor(TSTheme.accent.opacity(0.3)), alignment: .top)
        }
    }

    // MARK: - Talent Grid
    private var talentGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 170, maximum: 220), spacing: TSTheme.Spacing.md)],
                spacing: TSTheme.Spacing.md
            ) {
                ForEach(vm.filteredTalents) { talent in
                    TalentCardView(talent: talent, isShortlisted: vm.isShortlisted(talent), showPhoto: payment.hasProducerPro)
                        .onTapGesture { vm.selectTalent(talent) }
                        .contextMenu {
                            Button {
                                vm.toggleShortlist(for: talent)
                            } label: {
                                Label(
                                    vm.isShortlisted(talent) ? "Remove from Shortlist" : "Add to Shortlist",
                                    systemImage: vm.isShortlisted(talent) ? "heart.slash" : "heart.fill"
                                )
                            }
                        }
                }
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.bottom, 100)
        }
    }

    private var talentList: some View {
        ScrollView {
            LazyVStack(spacing: TSTheme.Spacing.sm) {
                ForEach(vm.filteredTalents) { talent in
                    HStack(spacing: TSTheme.Spacing.md) {
                        // Avatar / Fotoğraf
                        ZStack {
                            Circle()
                                .fill(talent.fameTier.color.opacity(0.15))
                                .frame(width: 56, height: 56)

                            if payment.hasProducerPro, let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                                AsyncImage(url: url) { phase in
                                    switch phase {
                                    case .success(let img):
                                        img.resizable()
                                            .scaledToFill()
                                            .frame(width: 56, height: 56)
                                            .clipShape(Circle())
                                    case .failure(_), .empty:
                                        Text(talent.avatarInitials)
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(talent.fameTier.color)
                                    @unknown default:
                                        ProgressView().tint(TSTheme.accent)
                                    }
                                }
                            } else if payment.hasProducerPro {
                                Text(talent.avatarInitials)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(talent.fameTier.color)
                            } else {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 22))
                                    .foregroundColor(TSTheme.textTertiary)
                                    .overlay(
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.white)
                                            .offset(x: 16, y: 16)
                                    )
                            }
                        }

                        // Info
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(talent.fullName)
                                    .font(TSTheme.Font.headline)
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Text(talent.fameTier.rawValue)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(talent.fameTier.color)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(talent.fameTier.color.opacity(0.12))
                                    .cornerRadius(TSTheme.Radius.full)
                            }
                            if let genre = talent.preferredGenres.first {
                                Text(genre.rawValue)
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textSecondary)
                            }
                            HStack(spacing: 12) {
                                if talent.age > 0 {
                                    Label("\(talent.age)", systemImage: "person")
                                        .font(TSTheme.Font.micro)
                                        .foregroundColor(TSTheme.textTertiary)
                                }
                                if !talent.nationality.isEmpty {
                                    Label(talent.nationality, systemImage: "globe")
                                        .font(TSTheme.Font.micro)
                                        .foregroundColor(TSTheme.textTertiary)
                                }
                            }
                        }

                        // Shortlist button
                        Button {
                            vm.toggleShortlist(for: talent)
                        } label: {
                            Image(systemName: vm.isShortlisted(talent) ? "heart.fill" : "heart")
                                .font(.system(size: 18))
                                .foregroundColor(vm.isShortlisted(talent) ? TSTheme.accent : TSTheme.textTertiary)
                        }
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                    .onTapGesture { vm.selectTalent(talent) }
                }
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.bottom, 100)
        }
    }
    
    // MARK: - Empty State
    
    private var emptyState: some View {
        VStack(spacing: TSTheme.Spacing.lg) {
            Spacer()
            Image(systemName: "person.crop.rectangle.badge.plus").font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
            Text(lz("no_talents")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textSecondary)
            Text(lz("try_filters")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
            Button("Clear All Filters") { vm.clearFilters() }.buttonStyle(SecondaryButtonStyle())
            Spacer()
        }
    }
    
    // MARK: - Active Chip
    
    private func activeChip(label: String, color: Color = TSTheme.accent, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Text(label).font(TSTheme.Font.micro).lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(color.opacity(0.2))
        .foregroundColor(color)
        .cornerRadius(TSTheme.Radius.full)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.full).stroke(color.opacity(0.4), lineWidth: 0.5))
    }
}

// MARK: - Filter Sheet View

struct FilterSheetView: View {
    @ObservedObject var vm: DiscoveryViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {

                        // Show Genre — PRIMARY filter
                        filterSection(title: "Show Genre", icon: "tv.fill", color: TSTheme.accent) {
                            ChipGrid {
                                ForEach(RealityShowGenre.allCases) { genre in
                                    toggleChip(label: genre.shortName, icon: genre.icon, color: genre.color,
                                               isSelected: vm.filters.selectedGenres.contains(genre)) {
                                        vm.filters.selectedGenres.formSymmetricDifference([genre])
                                        vm.applyFilters()
                                    }
                                }
                            }
                        }

                        Divider().background(TSTheme.border)

                        // On-Screen Persona
                        filterSection(title: "On-Screen Persona", icon: "theatermasks.fill", color: .purple) {
                            ChipGrid {
                                ForEach(Archetype.allCases) { archetype in
                                    toggleChip(label: archetype.rawValue, icon: archetype.icon, color: archetype.color,
                                               isSelected: vm.filters.selectedArchetypes.contains(archetype)) {
                                        vm.filters.selectedArchetypes.formSymmetricDifference([archetype])
                                        vm.applyFilters()
                                    }
                                }
                            }
                        }

                        Divider().background(TSTheme.border)

                        // Gender
                        filterSection(title: "Gender", icon: "person.fill", color: TSTheme.info) {
                            ChipGrid {
                                ForEach(Gender.allCases) { g in
                                    toggleChip(label: g.rawValue,
                                               isSelected: vm.filters.selectedGenders.contains(g)) {
                                        vm.filters.selectedGenders.formSymmetricDifference([g])
                                        vm.applyFilters()
                                    }
                                }
                            }
                        }

                        Divider().background(TSTheme.border)

                        // Availability
                        filterSection(title: "Availability", icon: "clock.fill", color: TSTheme.success) {
                            ChipGrid {
                                ForEach(AvailabilityStatus.allCases) { a in
                                    toggleChip(label: a.rawValue, icon: a.icon, color: a.color,
                                               isSelected: vm.filters.selectedAvailability.contains(a)) {
                                        vm.filters.selectedAvailability.formSymmetricDifference([a])
                                        vm.applyFilters()
                                    }
                                }
                            }
                        }

                        Divider().background(TSTheme.border)

                        // Language
                        filterSection(title: "Language", icon: "globe", color: .blue) {
                            ChipGrid {
                                ForEach(Language.allCases) { lang in
                                    toggleChip(label: "\(lang.flag) \(lang.rawValue)",
                                               isSelected: vm.filters.selectedLanguages.contains(lang)) {
                                        vm.filters.selectedLanguages.formSymmetricDifference([lang])
                                        vm.applyFilters()
                                    }
                                }
                            }
                        }

                        Divider().background(TSTheme.border)

                        // Fame Tier
                        filterSection(title: "Fame Level", icon: "star.fill", color: TSTheme.warning) {
                            ChipGrid {
                                ForEach(FameTier.allCases, id: \.self) { tier in
                                    toggleChip(label: tier.rawValue, icon: tier.icon, color: tier.color,
                                               isSelected: vm.filters.selectedFameTiers.contains(tier)) {
                                        vm.filters.selectedFameTiers.formSymmetricDifference([tier])
                                        vm.applyFilters()
                                    }
                                }
                            }
                        }

                        Divider().background(TSTheme.border)

                        // Quick Filters
                        filterSection(title: "Quick Filters", icon: "bolt.fill", color: TSTheme.accent) {
                            ChipGrid {
                                toggleChip(label: "Verified Only", icon: "checkmark.seal.fill",
                                           color: TSTheme.success, isSelected: vm.filters.verifiedOnly) {
                                    vm.filters.verifiedOnly.toggle(); vm.applyFilters()
                                }
                                toggleChip(label: "Willing to Travel", icon: "airplane",
                                           color: .cyan, isSelected: vm.filters.willingToTravelOnly) {
                                    vm.filters.willingToTravelOnly.toggle(); vm.applyFilters()
                                }
                                toggleChip(label: "Reality Experience", icon: "eye.fill",
                                           color: .orange, isSelected: vm.filters.hasRealityExpOnly) {
                                    vm.filters.hasRealityExpOnly.toggle(); vm.applyFilters()
                                }
                                toggleChip(label: "Has Video", icon: "video.fill",
                                           color: .pink, isSelected: vm.filters.hasVideoOnly) {
                                    vm.filters.hasVideoOnly.toggle(); vm.applyFilters()
                                }
                            }
                        }

                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.top, TSTheme.Spacing.lg)
                }
            }
            .navigationTitle(lz("advanced_filters"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if vm.filters.hasActiveFilters {
                        Button("Clear All") { vm.clearFilters() }.foregroundColor(TSTheme.danger)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }
                        .foregroundColor(TSTheme.accent).fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(TSTheme.surfacePrimary)
    }

    private func filterSection<Content: View>(title: String, icon: String, color: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            HStack(spacing: TSTheme.Spacing.sm) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundColor(color)
                Text(title).font(.system(size: 13, weight: .bold)).foregroundColor(TSTheme.textPrimary).textCase(.uppercase).tracking(1)
            }
            content()
        }
    }

    private func toggleChip(label: String, icon: String? = nil, color: Color = TSTheme.accent, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon { Image(systemName: icon).font(.system(size: 10)) }
                Text(label).font(TSTheme.Font.micro).lineLimit(1)
                if isSelected { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(isSelected ? color.opacity(0.2) : TSTheme.surfaceSecondary)
            .foregroundColor(isSelected ? color : TSTheme.textTertiary)
            .cornerRadius(TSTheme.Radius.full)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.full)
                .stroke(isSelected ? color.opacity(0.5) : TSTheme.border.opacity(0.5), lineWidth: 0.5))
        }
        .animation(.easeInOut(duration: 0.1), value: isSelected)
    }
}

// MARK: - ChipGrid (proper wrapping layout)

struct ChipGrid<Content: View>: View {
    @ViewBuilder let content: Content
    
    var body: some View {
        // iOS 16+ Layout protocol ile gerçek wrapping
        _ChipFlowLayout(spacing: 8) {
            content
        }
    }
}

// iOS 16+ Layout protokolü — gerçek wrapping
struct _ChipFlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var height: CGFloat = 0
        var currentRowWidth: CGFloat = 0
        var currentRowHeight: CGFloat = 0
        
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentRowWidth + size.width > maxWidth && currentRowWidth > 0 {
                height += currentRowHeight + spacing
                currentRowWidth = 0
                currentRowHeight = 0
            }
            currentRowWidth += size.width + spacing
            currentRowHeight = max(currentRowHeight, size.height)
        }
        height += currentRowHeight
        
        return CGSize(width: maxWidth, height: height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Trending Stories Strip

struct TrendingStoriesStrip: View {
    let talents: [TalentProfile]
    let showPhoto: Bool
    let onTap: (TalentProfile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Başlık
            HStack(spacing: 6) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(TSTheme.accent)
                Text(lz("most_viewed"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(TSTheme.textSecondary)
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.top, TSTheme.Spacing.md)
            .padding(.bottom, 6)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(talents.enumerated()), id: \.element.id) { index, talent in
                        TrendingStoryItem(
                            talent: talent,
                            rank: index + 1,
                            showPhoto: showPhoto,
                            onTap: { onTap(talent) }
                        )
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.lg)
                .padding(.bottom, TSTheme.Spacing.md)
            }

            Divider()
                .background(TSTheme.border)
        }
        .background(TSTheme.background)
    }
}

struct TrendingStoryItem: View {
    let talent: TalentProfile
    let rank: Int
    let showPhoto: Bool
    let onTap: () -> Void

    private var ringColor: Color {
        switch rank {
        case 1: return Color(hex: "FFD700")
        case 2: return Color(hex: "C0C0C0")
        case 3: return Color(hex: "CD7F32")
        default: return talent.fameTier.color
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    // Gradient halka
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: rank <= 3
                                    ? [ringColor, ringColor.opacity(0.5)]
                                    : [talent.fameTier.color, talent.fameTier.color.opacity(0.4)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2.5
                        )
                        .frame(width: 66, height: 66)

                    // İç daire — fotoğraf veya initials
                    Circle()
                        .fill(talent.fameTier.color.opacity(0.15))
                        .frame(width: 59, height: 59)
                        .overlay(
                            Group {
                                if showPhoto, let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                                    AsyncImage(url: url) { phase in
                                        switch phase {
                                        case .success(let img):
                                            img.resizable()
                                                .scaledToFill()
                                        case .empty:
                                            ProgressView().tint(TSTheme.accent).scaleEffect(0.6)
                                        default:
                                            Text(talent.avatarInitials)
                                                .font(.system(size: 18, weight: .bold))
                                                .foregroundColor(talent.fameTier.color)
                                        }
                                    }
                                } else {
                                    Text(talent.avatarInitials)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(talent.fameTier.color)
                                }
                            }
                        )
                        .clipShape(Circle())

                    // Top 3 rozeti
                    if rank <= 3 {
                        ZStack {
                            Circle()
                                .fill(ringColor)
                                .frame(width: 18, height: 18)
                            Text("\(rank)")
                                .font(.system(size: 10, weight: .black))
                                .foregroundColor(rank == 1 ? .black : .white)
                        }
                        .offset(x: 2, y: 2)
                    }
                }

                // İsim
                Text(talent.firstName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(TSTheme.textPrimary)
                    .lineLimit(1)
                    .frame(width: 66)

                // View sayısı
                HStack(spacing: 2) {
                    Image(systemName: "eye")
                        .font(.system(size: 9))
                        .foregroundColor(TSTheme.textTertiary)
                    Text(talent.profileViews.formattedCount)
                        .font(.system(size: 10))
                        .foregroundColor(TSTheme.textTertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Int format helper (1.2K, 3.8K vb.)
private extension Int {
    var formattedCount: String {
        if self >= 1000 {
            let k = Double(self) / 1000.0
            return String(format: k.truncatingRemainder(dividingBy: 1) == 0 ? "%.0fK" : "%.1fK", k)
        }
        return "\(self)"
    }
}
