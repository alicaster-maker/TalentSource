// DiscoveryFeedView.swift
// TalentSource — TikTok-style vertical swipe discovery feed
// v2: Fixed overlap, added Top 5 strip, search, correct padding

import SwiftUI

// MARK: - Root Feed Container

struct DiscoveryFeedView: View {
    @EnvironmentObject private var vm: DiscoveryFeedViewModel
    @EnvironmentObject private var payment: PaymentService
    @EnvironmentObject private var authVM: AuthViewModel

    @State private var selectedTalent: TalentProfile? = nil
    @State private var showProUpsell   = false
    @State private var showFilterSheet = false
    @State private var showSearch      = false
    @State private var viewMode: DiscoveryViewMode = .swipe

    enum DiscoveryViewMode { case swipe, list }

    var body: some View {
        ZStack(alignment: .top) {
            TSTheme.background.ignoresSafeArea()

            switch vm.feedState {
            case .loading:
                SkeletonFeedView()
            case .empty:
                EmptyFeedView()
            case .error(let msg):
                ErrorFeedView(message: msg) { vm.reload() }
            case .loaded:
                if viewMode == .swipe {
                    feedPager
                } else {
                    feedList
                }
            }

            // Top bar always on top
            if viewMode == .swipe {
                floatingTopBar
            } else {
                listTopBar
            }
        }
        .ignoresSafeArea(edges: .top)
        .sheet(item: $selectedTalent) { talent in
            TalentDetailView(
                talent: talent,
                isShortlisted: vm.isShortlisted(talent),
                onToggleShortlist: { vm.toggleShortlist(talent) }
            )
            .environmentObject(payment)
            .environmentObject(authVM)
        }
        .sheet(isPresented: $showProUpsell) { ProUpsellSheet().environmentObject(payment) }
        .sheet(isPresented: $showFilterSheet) { FeedFilterSheet(vm: vm) }
        .sheet(isPresented: $showSearch) {
            FeedSearchSheet(vm: vm, onSelect: { selectedTalent = $0 })
                .environmentObject(payment)
                .environmentObject(authVM)
        }
        .onAppear { vm.loadFeed() }
    }

    // MARK: Pager

    private var feedPager: some View {
        TabView(selection: $vm.currentIndex) {
            ForEach(Array(vm.feed.enumerated()), id: \.element.id) { idx, item in
                SwipeTalentCard(
                    item: item,
                    onViewProfile: { selectedTalent = item.talent },
                    onShortlist:   { vm.toggleShortlist(item.talent) },
                    isShortlisted: vm.isShortlisted(item.talent)
                )
                .tag(idx)
                .onAppear {
                    if idx >= vm.feed.count - 3 { vm.loadMore() }
                    vm.markViewed(item.talent)
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                }
            }
            if case .loaded = vm.feedState {
                EndOfFeedView { vm.reload() }.tag(vm.feed.count)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea(edges: .top)
    }

    // MARK: Feed List View

    private var feedList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                // Spacer for navigation bar
                Color.clear.frame(height: safeTopPad + 56)

                ForEach(Array(vm.feed.enumerated()), id: \.element.id) { idx, item in
                    FeedListRow(
                        item: item,
                        onViewProfile: { selectedTalent = item.talent },
                        onShortlist:   { vm.toggleShortlist(item.talent) },
                        isShortlisted: vm.isShortlisted(item.talent)
                    )
                    .onAppear {
                        if idx >= vm.feed.count - 3 { vm.loadMore() }
                    }

                    Divider()
                        .padding(.leading, 80)
                }

                if !vm.feed.isEmpty {
                    Button { vm.reload() } label: {
                        Label(lz("refresh_feed"), systemImage: "arrow.clockwise")
                            .font(TSTheme.Font.body.weight(.semibold))
                            .foregroundColor(TSTheme.accent)
                    }
                    .padding(.vertical, 24)
                }
            }
        }
        .background(TSTheme.background)
        .ignoresSafeArea(edges: .top)
    }

    // MARK: List Top Bar (shown in list mode, solid background)

    private var listTopBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                // List / Swipe toggle — LEFT side
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { viewMode = .swipe }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(TSTheme.accent)
                        .frame(width: 40, height: 40)
                        .background(TSTheme.accent.opacity(0.1), in: Circle())
                        .overlay(Circle().stroke(TSTheme.accent.opacity(0.3), lineWidth: 1))
                }

                Text("TalentSource")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(TSTheme.textPrimary)

                Spacer()

                // Search
                Button { showSearch = true } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(TSTheme.textSecondary)
                        .frame(width: 40, height: 40)
                }

                // Filter
                Button {
                    if payment.hasProducerPro { showFilterSheet = true }
                    else { showProUpsell = true }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(TSTheme.textSecondary)
                            .frame(width: 40, height: 40)
                        if vm.activeFilterCount > 0 {
                            Circle().fill(TSTheme.accent).frame(width: 10, height: 10).offset(x: 2, y: -2)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, safeTopPad)
            .padding(.bottom, 8)
            .background(.ultraThinMaterial)
            .overlay(alignment: .bottom) {
                Divider()
            }
        }
    }

    // MARK: Floating Top Bar

    private var safeTopPad: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.statusBarManager?.statusBarFrame.height ?? 44
    }

    private var floatingTopBar: some View {
        VStack(spacing: 0) {
            // Dark gradient behind bar so text is always readable
            LinearGradient(
                colors: [.black.opacity(0.70), .black.opacity(0.30), .clear],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: safeTopPad + 44 + 80)
            .allowsHitTesting(false)
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    // Row: Logo + Search + Filter
                    HStack(spacing: 10) {
                        // List view toggle — LEFT side
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) { viewMode = .list }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(.ultraThinMaterial.opacity(0.6), in: Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 0.5))
                        }

                        Text("TalentSource")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)

                        Spacer()

                        // Search button
                        Button { showSearch = true } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(.ultraThinMaterial.opacity(0.6), in: Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 0.5))
                        }

                        // Filter button — pro gated
                        Button {
                            if payment.hasProducerPro { showFilterSheet = true }
                            else { showProUpsell = true }
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(.ultraThinMaterial.opacity(0.6), in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 0.5))
                                if vm.activeFilterCount > 0 {
                                    Circle().fill(TSTheme.accent).frame(width: 10, height: 10).offset(x: 2, y: -2)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, safeTopPad)

                    // Top 5 most visited strip
                    topVisitedStrip.padding(.horizontal, 16)
                }
            }
        }
    }

    // MARK: Top 5 Strip

    private var topVisitedStrip: some View {
        let top5 = Array(vm.allTalents.sorted { $0.profileViews > $1.profileViews }.prefix(5))
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Text(lz("most_viewed_talents"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                    .fixedSize()

                ForEach(Array(top5.enumerated()), id: \.element.id) { idx, talent in
                    Button { selectedTalent = talent } label: {
                        TopVisitedBubble(talent: talent, rank: idx + 1)
                    }
                    .buttonStyle(ScalePressStyle())
                }
            }
        }
    }
}

// MARK: - Top Visited Bubble

struct TopVisitedBubble: View {
    let talent: TalentProfile
    let rank: Int

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(talent.fameTier.color.opacity(0.25))
                    .frame(width: TSTheme.Size.avatarSmall, height: TSTheme.Size.avatarSmall)

                if let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill()
                                .frame(width: TSTheme.Size.avatarSmall, height: TSTheme.Size.avatarSmall).clipShape(Circle())
                        } else {
                            Text(talent.avatarInitials)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(talent.fameTier.color)
                        }
                    }
                } else {
                    Text(talent.avatarInitials)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(talent.fameTier.color)
                }
            }
            .avatarGlowRing(color: talent.fameTier.color)

            Text(talent.firstName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.ultraThinMaterial.opacity(0.55), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.5))
    }
}


// MARK: - Feed List Row

struct FeedListRow: View {
    let item: FeedItem
    let onViewProfile: () -> Void
    let onShortlist: () -> Void
    let isShortlisted: Bool

    @State private var shortlistBounce = false

    private var talent: TalentProfile { item.talent }

    var body: some View {
        HStack(spacing: 14) {

            // Avatar
            ZStack {
                if let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill()
                                .frame(width: 60, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        } else {
                            initialsAvatar
                        }
                    }
                } else {
                    initialsAvatar
                }

                // Boost badge overlay
                if item.isBoosted {
                    VStack {
                        Spacer()
                        HStack {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 7, weight: .black))
                                .foregroundColor(.black)
                                .padding(3)
                                .background(TSTheme.accent)
                                .clipShape(Circle())
                            Spacer()
                        }
                    }
                    .frame(width: 60, height: 60)
                }
            }
            .frame(width: 60, height: 60)

            // Info
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(talent.fullName)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    if talent.isVerified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11))
                            .foregroundColor(TSTheme.accent)
                    }
                    Spacer()
                    // Fame tier pill
                    HStack(spacing: 3) {
                        Image(systemName: talent.fameTier.icon).font(.system(size: 8))
                        Text(talent.fameTier.rawValue).font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(talent.fameTier.color)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(talent.fameTier.color.opacity(0.12))
                    .clipShape(Capsule())
                }

                HStack(spacing: 10) {
                    if talent.age > 0 {
                        Label("\(talent.age)", systemImage: "person")
                            .font(.system(size: 11)).foregroundColor(TSTheme.textTertiary)
                    }
                    if !talent.cityOfResidence.isEmpty {
                        let country = CountryEntry.find(code: talent.countryCode)?.name ?? talent.countryCode
                        Label([talent.cityOfResidence, country].filter { !$0.isEmpty }.joined(separator: ", "),
                              systemImage: "location.fill")
                            .font(.system(size: 11)).foregroundColor(TSTheme.textTertiary)
                            .lineLimit(1)
                    }
                }

                if let genre = talent.preferredGenres.first {
                    Text(genre.rawValue)
                        .font(.system(size: 11))
                        .foregroundColor(TSTheme.textSecondary)
                        .lineLimit(1)
                }

                if let pct = item.aiMatchPercent {
                    HStack(spacing: 4) {
                        Image(systemName: "brain.head.profile.fill").font(.system(size: 9))
                        Text("AI Match  \(pct)%").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(TSTheme.accent)
                }
            }

            // Actions column
            VStack(spacing: 10) {
                // View profile
                Button(action: onViewProfile) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(TSTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Shortlist
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.5)) { shortlistBounce = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { shortlistBounce = false }
                    onShortlist()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: isShortlisted ? "star.fill" : "star")
                        .font(.system(size: 14))
                        .foregroundColor(isShortlisted ? .yellow : TSTheme.textTertiary)
                        .frame(width: 34, height: 34)
                        .background(TSTheme.surfacePrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(TSTheme.border, lineWidth: 0.5)
                        )
                        .scaleEffect(shortlistBounce ? 1.25 : 1.0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(TSTheme.background)
        .contentShape(Rectangle())
        .onTapGesture { onViewProfile() }
    }

    private var initialsAvatar: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(talent.fameTier.color.opacity(0.2))
                .frame(width: 60, height: 60)
            Text(talent.avatarInitials)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(talent.fameTier.color)
        }
    }
}

// MARK: - Swipe Talent Card

struct SwipeTalentCard: View {
    let item: FeedItem
    let onViewProfile: () -> Void
    let onShortlist: () -> Void
    let isShortlisted: Bool

    @State private var imageLoaded     = false
    @State private var shortlistBounce = false
    @State private var risingPulse     = false
    @EnvironmentObject private var authVM: AuthViewModel

    private var talent: TalentProfile { item.talent }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                heroImage(size: geo.size)

                // Bottom gradient scrim
                LinearGradient(
                    stops: [
                        .init(color: .clear,               location: 0.22),
                        .init(color: .black.opacity(0.25), location: 0.45),
                        .init(color: .black.opacity(0.65), location: 0.68),
                        .init(color: .black.opacity(0.92), location: 1.0)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()

                if item.isBoosted { boostGlow }

                // Info + action — above tab bar
                VStack(alignment: .leading, spacing: 0) {
                    infoSection
                        .padding(.horizontal, 20)
                        .padding(.bottom, 14)

                    // Self tape story ring — bottom left
                    HStack(alignment: .bottom) {
                        SelfTapeStoryButton(
                            talent: talent,
                            isOwnProfile: false,
                            viewerIDs: talent.selfTapeViewerIDs
                        )
                        .padding(.leading, 16)
                        .padding(.bottom, 8)
                        .opacity(talent.selfTapeVideoURL == nil ? 0 : 1)
                        .allowsHitTesting(talent.selfTapeVideoURL != nil)

                        Spacer()
                    }

                    actionBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, max(geo.safeAreaInsets.bottom, 16) + 8)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    // Hero image
    @ViewBuilder
    private func heroImage(size: CGSize) -> some View {
        if let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                        .frame(width: size.width * 1.13, height: size.height * 1.13)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .onAppear { withAnimation(.easeIn(duration: 0.25)) { imageLoaded = true } }
                case .empty:
                    ShimmerView().frame(width: size.width, height: size.height)
                default:
                    initialsView(size: size)
                }
            }
            .opacity(imageLoaded ? 1 : 0)
        } else {
            initialsView(size: size).onAppear { imageLoaded = true }
        }
    }

    private func initialsView(size: CGSize) -> some View {
        ZStack {
            LinearGradient(colors: [talent.fameTier.color.opacity(0.5), TSTheme.background],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(talent.avatarInitials)
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(width: size.width, height: size.height)
    }

    // Boost border
    private var boostGlow: some View {
        RoundedRectangle(cornerRadius: 0)
            .stroke(
                LinearGradient(colors: [TSTheme.accent, TSTheme.accent.opacity(0.2), .clear],
                               startPoint: .top, endPoint: .center),
                lineWidth: 3
            )
            .ignoresSafeArea().allowsHitTesting(false)
    }

    // Info section
    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if item.isBoosted {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold))
                    Text("FEATURED").font(.system(size: 9, weight: .black)).tracking(1)
                }
                .foregroundColor(.black)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(TSTheme.accent).clipShape(Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(talent.fullName)
                    .font(TSTheme.Font.display)
                    .foregroundColor(.white)
                if talent.age > 0 {
                    Text("\(talent.age)")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundColor(.white.opacity(0.75))
                }
                if talent.isVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 17))
                        .foregroundColor(TSTheme.accent)
                        .shadow(color: TSTheme.accent.opacity(0.6), radius: 5)
                }
            }

            HStack(spacing: 8) {
                if !talent.cityOfResidence.isEmpty || !talent.countryCode.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "location.fill").font(.system(size: 10))
                        let countryName = CountryEntry.find(code: talent.countryCode)?.name ?? talent.countryCode
                        Text([talent.cityOfResidence, countryName].filter { !$0.isEmpty }.joined(separator: ", "))
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(.white.opacity(0.70))
                }

                HStack(spacing: 4) {
                    Image(systemName: talent.fameTier.icon).font(.system(size: 9))
                    Text(talent.fameTier.rawValue).font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(talent.fameTier.color)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(talent.fameTier.color.opacity(0.2))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(talent.fameTier.color.opacity(0.4), lineWidth: 0.5))
                .if(talent.fameTier == .rising) { $0.pulseAnimation() }
            }

            if !talent.headline.isEmpty {
                Text(talent.headline)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(2).padding(.top, 2)
            }

            if let pct = item.aiMatchPercent {
                HStack(spacing: 5) {
                    Image(systemName: "brain.head.profile.fill").font(.system(size: 11))
                    Text("AI Match  \(pct)%").font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(.ultraThinMaterial.opacity(0.55), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.5))
            }
        }
    }

    // Action bar
    private var actionBar: some View {
        HStack(spacing: 10) {
            Button(action: onViewProfile) {
                HStack(spacing: 7) {
                    Image(systemName: "eye.fill").font(.system(size: 14, weight: .semibold))
                    Text(lz("view_profile")).font(.system(size: 14, weight: .semibold))
                }
            }
            .buttonStyle(ViewProfileButtonStyle())

            Button {
                withAnimation(TSTheme.Animation.spring) { shortlistBounce = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { shortlistBounce = false }
                onShortlist()
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } label: {
                Image(systemName: isShortlisted ? "star.fill" : "star")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(isShortlisted ? .yellow : .white)
                    .frame(width: TSTheme.Size.starButton, height: TSTheme.Size.starButton)
                    .background(.ultraThinMaterial.opacity(0.65), in: RoundedRectangle(cornerRadius: TSTheme.Size.ctaRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Size.ctaRadius, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 0.5))
                    .scaleEffect(shortlistBounce ? 1.28 : 1.0)
            }
        }
    }
}

// MARK: - Feed Search Sheet

struct FeedSearchSheet: View {
    @ObservedObject var vm: DiscoveryFeedViewModel
    let onSelect: (TalentProfile) -> Void

    @EnvironmentObject private var payment: PaymentService
    @EnvironmentObject private var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    private var results: [TalentProfile] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return vm.allTalents }
        return vm.allTalents.filter {
            $0.fullName.lowercased().contains(q)
            || $0.headline.lowercased().contains(q)
            || $0.cityOfResidence.lowercased().contains(q)
            || $0.preferredGenres.contains(where: { $0.rawValue.lowercased().contains(q) })
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    // Search bar
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundColor(TSTheme.textTertiary)
                        TextField(lz("search_placeholder"), text: $query)
                            .focused($focused)
                            .foregroundColor(TSTheme.textPrimary)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary)
                            }
                        }
                    }
                    .padding(12)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(12)
                    .padding(.horizontal, 16).padding(.vertical, 12)

                    Divider()

                    if results.isEmpty {
                        Spacer()
                        VStack(spacing: 12) {
                            Image(systemName: "person.slash").font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                            Text(lz("no_talents_found")).foregroundColor(TSTheme.textSecondary)
                        }
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(results) { talent in
                                    Button {
                                        dismiss()
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onSelect(talent) }
                                    } label: { SearchResultRow(talent: talent) }
                                    Divider().padding(.leading, 68)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(lz("search"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("cancel")) { dismiss() }.foregroundColor(TSTheme.accent)
                }
            }
            .onAppear { focused = true }
        }
    }
}

struct SearchResultRow: View {
    let talent: TalentProfile
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(talent.fameTier.color.opacity(0.2)).frame(width: 46, height: 46)
                if let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill().frame(width: 46, height: 46).clipShape(Circle())
                        } else {
                            Text(talent.avatarInitials).font(.system(size: 16, weight: .bold)).foregroundColor(talent.fameTier.color)
                        }
                    }
                } else {
                    Text(talent.avatarInitials).font(.system(size: 16, weight: .bold)).foregroundColor(talent.fameTier.color)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(talent.fullName).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                    if talent.isVerified {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 12)).foregroundColor(TSTheme.accent)
                    }
                }
                Text(talent.headline.isEmpty ? talent.fameTier.rawValue : talent.headline)
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13)).foregroundColor(TSTheme.textTertiary)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}

// MARK: - Shimmer / Skeleton

struct ShimmerView: View {
    @State private var phase: CGFloat = -1
    var body: some View {
        GeometryReader { _ in
            ZStack {
                Color(white: 0.12)
                LinearGradient(colors: [.clear, Color.white.opacity(0.08), .clear],
                               startPoint: .init(x: phase, y: 0), endPoint: .init(x: phase + 0.5, y: 1))
            }
        }
        .onAppear { withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { phase = 1.5 } }
    }
}

struct SkeletonFeedView: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            ShimmerView().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.15)).frame(width: 200, height: 28)
                RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.10)).frame(width: 140, height: 18)
                RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.10)).frame(width: 220, height: 16)
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.15)).frame(height: 50)
                    RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.10)).frame(width: 50, height: 50)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 80)
        }
    }
}

// MARK: - Edge States

struct EmptyFeedView: View {
    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "person.3.fill").font(.system(size: 56)).foregroundColor(TSTheme.textTertiary)
                Text(lz("no_talents_found")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                Text(lz("adjust_filters")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).multilineTextAlignment(.center)
            }.padding()
        }
    }
}

struct ErrorFeedView: View {
    let message: String; let onRetry: () -> Void
    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "wifi.slash").font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                Text(lz("something_went_wrong")).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                Button(action: onRetry) {
                    Text(lz("retry")).font(TSTheme.Font.body.weight(.semibold)).foregroundColor(.white)
                        .padding(.horizontal, 32).padding(.vertical, 12).background(TSTheme.accent).clipShape(Capsule())
                }
            }
        }
    }
}

struct EndOfFeedView: View {
    let onReload: () -> Void
    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundColor(TSTheme.accent)
                Text(lz("youve_seen_everyone")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary).multilineTextAlignment(.center)
                Text(lz("refresh_for_new")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).multilineTextAlignment(.center)
                Button(action: onReload) {
                    Label(lz("refresh_feed"), systemImage: "arrow.clockwise")
                        .font(TSTheme.Font.body.weight(.semibold)).foregroundColor(.white)
                        .padding(.horizontal, 28).padding(.vertical, 14)
                        .background(TSTheme.accent).clipShape(Capsule())
                        .shadow(color: TSTheme.accent.opacity(0.45), radius: 10, y: 4)
                }
            }.padding(.horizontal, 40)
        }
    }
}

// MARK: - Pro Upsell Sheet

struct ProUpsellSheet: View {
    @EnvironmentObject private var payment: PaymentService
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: 32) {
                    Spacer()
                    ZStack {
                        Circle().fill(TSTheme.accent.opacity(0.12)).frame(width: 100, height: 100)
                        Image(systemName: "slider.horizontal.3").font(.system(size: 36, weight: .semibold)).foregroundColor(TSTheme.accent)
                    }
                    VStack(spacing: 12) {
                        Text(lz("unlock_advanced_filters")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary).multilineTextAlignment(.center)
                        Text(lz("pro_filter_desc")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).multilineTextAlignment(.center)
                    }.padding(.horizontal, 32)
                    VStack(alignment: .leading, spacing: 14) {
                        proRow(icon: "line.3.horizontal.decrease.circle.fill", text: lz("pro_filter_age_height"))
                        proRow(icon: "star.fill",                              text: lz("pro_filter_fame"))
                        proRow(icon: "brain.head.profile.fill",               text: lz("pro_filter_ai_match"))
                        proRow(icon: "video.fill",                             text: lz("pro_filter_video_only"))
                    }.padding(.horizontal, 32)
                    Spacer()
                    Button { dismiss() } label: {
                        HStack { Image(systemName: "crown.fill"); Text(lz("upgrade_to_pro")).fontWeight(.bold) }
                            .foregroundColor(.white).frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(TSTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: TSTheme.accent.opacity(0.5), radius: 12, y: 4)
                    }.padding(.horizontal, 24).padding(.bottom, 16)
                    Text(lz("cancel_anytime")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary).padding(.bottom, 24)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary) }
                }
            }
        }
    }
    private func proRow(icon: String, text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 18)).foregroundColor(TSTheme.accent).frame(width: 28)
            Text(text).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
            Spacer()
        }
    }
}

// MARK: - Feed Filter Sheet

struct FeedFilterSheet: View {
    @ObservedObject var vm: DiscoveryFeedViewModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        filterSection(title: lz("filter_gender")) {
                            FlexWrap { ForEach(Gender.allCases) { g in FilterChip(label: g.rawValue, isSelected: vm.filterGenders.contains(g)) { vm.toggleGender(g) } } }
                        }
                        filterSection(title: lz("filter_genre")) {
                            FlexWrap { ForEach(RealityShowGenre.allCases) { g in FilterChip(label: g.localizedName, isSelected: vm.filterGenres.contains(g)) { vm.toggleGenre(g) } } }
                        }
                        filterSection(title: lz("filter_availability")) {
                            FlexWrap { ForEach(AvailabilityStatus.allCases) { a in FilterChip(label: a.localizedName, isSelected: vm.filterAvailability.contains(a)) { vm.toggleAvailability(a) } } }
                        }
                        filterSection(title: lz("filter_extras")) {
                            VStack(spacing: 0) {
                                Toggle(lz("verified_only"),     isOn: $vm.filterVerifiedOnly).toggleStyle(SwitchToggleStyle(tint: TSTheme.accent)).padding(.vertical, 12)
                                Divider()
                                Toggle(lz("has_video_only"),    isOn: $vm.filterHasVideoOnly).toggleStyle(SwitchToggleStyle(tint: TSTheme.accent)).padding(.vertical, 12)
                                Divider()
                                Toggle(lz("willing_to_travel"), isOn: $vm.filterWillingToTravel).toggleStyle(SwitchToggleStyle(tint: TSTheme.accent)).padding(.vertical, 12)
                            }
                            .foregroundColor(TSTheme.textPrimary)
                        }
                    }.padding(20)
                }
            }
            .navigationTitle(lz("filters"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(lz("reset_filters")) { vm.clearFilters(); vm.reload(); dismiss() }.foregroundColor(TSTheme.accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("apply")) { vm.applyFilters(); dismiss() }.fontWeight(.semibold).foregroundColor(TSTheme.accent)
                }
            }
        }
    }
    private func filterSection<C: View>(title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(TSTheme.Font.captionBold).foregroundColor(TSTheme.textTertiary).textCase(.uppercase).tracking(0.8)
            content()
        }
    }
}

// MARK: - Helpers

struct FlexWrap<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { _ChipFlowLayout(spacing: 8) { content } }
}

struct FilterChip: View {
    let label: String; let isSelected: Bool; let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            Text(label)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? .white : TSTheme.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(isSelected ? TSTheme.accent : TSTheme.surfacePrimary)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(isSelected ? TSTheme.accent : TSTheme.border, lineWidth: 0.5))
        }
        .animation(.easeInOut(duration: 0.15), value: isSelected)
    }
}
