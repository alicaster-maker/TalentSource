// ContentView.swift
// TalentSource

import SwiftUI
import PhotosUI
import Combine
import FirebaseFirestore

// MARK: - App Settings Enums
// MARK: - Root
struct ContentView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var settings: AppSettings
    
    var body: some View {
        Group {
            if authVM.sessionLoadFailed {
                // Firestore fetch failed — show retry
                SessionLoadErrorView {
                    Task { await authVM.retrySessionLoad() }
                }
            } else if !authVM.isAuthenticated {
                AuthView()
            } else if authVM.accountStatus == .frozen {
                FrozenAccountView()
                    .environmentObject(authVM)
            } else if authVM.currentUserType == nil && authVM.roleLocked {
                // Impossible state: role locked but no type — corrupt session
                SessionLoadErrorView {
                    Task {
                        authVM.showErrorMessage("Account data is incomplete. Retrying…")
                        await authVM.retrySessionLoad()
                    }
                }
            } else if authVM.currentUserType == nil && !authVM.roleLocked {
                // Authenticated but type not chosen yet (first login)
                Color.clear
                    .sheet(isPresented: .constant(true)) {
                        UserTypeSelectionSheet(rememberMe: !AdminService.shared.isAdminSession) {}
                            .environmentObject(authVM)
                            .interactiveDismissDisabled(true)
                            .presentationDetents([.medium])
                            .presentationDragIndicator(.hidden)
                    }
            } else if authVM.currentUserType == .talent && !authVM.hasCompletedOnboarding
                        && !AdminService.shared.isAdminSession {
                // Talent onboarding
                OnboardingContainerView {
                    Task {
                        await FirebaseService.shared.setOnboardingComplete()
                        authVM.hasCompletedOnboarding = true
                        authVM.persistSession()
                    }
                }
            } else if authVM.currentUserType == .producer && !authVM.hasCompletedOnboarding
                        && !AdminService.shared.isAdminSession {
                // Producer onboarding
                ProducerOnboardingView {
                    Task {
                        await FirebaseService.shared.setOnboardingComplete()
                        authVM.hasCompletedOnboarding = true
                        authVM.persistSession()
                    }
                }
            } else if authVM.currentUserType == .producer {
                ProducerTabView()
            } else {
                TalentTabView()
            }
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .environmentObject(settings)
        .animation(.easeInOut(duration: 0.3), value: authVM.isAuthenticated)
        .animation(.easeInOut(duration: 0.3), value: authVM.hasCompletedOnboarding)
        .task {
            await NotificationService.shared.requestPermission()
        }
    }
}

// MARK: - Session Load Error
struct SessionLoadErrorView: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            Spacer()
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 48))
                .foregroundColor(TSTheme.textTertiary)
            Text("Could not load account data")
                .font(TSTheme.Font.headline)
                .foregroundColor(TSTheme.textPrimary)
            Text("Please check your internet connection and try again.")
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, TSTheme.Spacing.xxl)
            Button(action: onRetry) {
                Text("Retry").fontWeight(.semibold).frame(maxWidth: .infinity)
            }
            .buttonStyle(GlowButtonStyle())
            .padding(.horizontal, TSTheme.Spacing.xxl)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TSTheme.background.ignoresSafeArea())
    }
}

// MARK: - Producer Tab
struct ProducerTabView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @StateObject private var messagingVM  = MessagingViewModel.shared
    @StateObject private var discoveryVM  = DiscoveryViewModel()
    @StateObject private var feedVM       = DiscoveryFeedViewModel()

    var body: some View {
        TabView {
            DiscoveryFeedView()
                .tabItem { Label(lz("discover"), systemImage: "sparkles") }
                .environmentObject(feedVM)
            ProducerFavoritesView()
                .tabItem { Label(lz("favorites"), systemImage: "star.fill") }
                .environmentObject(feedVM)
            CastingCallsView()
                .tabItem { Label(lz("casting"), systemImage: "megaphone.fill") }
            ProducerAIAssistantView()
                .tabItem { Label(lz("ai_assist"), systemImage: "brain.head.profile.fill") }
            MessagingView()
                .tabItem { Label(lz("messages"), systemImage: "bubble.left.and.bubble.right.fill") }
                .badge(messagingVM.totalUnread > 0 ? messagingVM.totalUnread : 0)
                .environmentObject(messagingVM)
            ProducerProfileView()
                .tabItem { Label(lz("profile"), systemImage: "person.fill") }
                .environmentObject(discoveryVM)
            ProducerSettingsView()
                .tabItem { Label(lz("settings"), systemImage: "gearshape.fill") }
        }
        .tint(TSTheme.accent)
        .environmentObject(messagingVM)
        .environmentObject(discoveryVM)
        .task {
            messagingVM.startConversationListener()
            feedVM.startFavoritesListener()
        }
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(TSTheme.surfacePrimary)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}

// MARK: - Talent Tab
struct TalentTabView: View {
    @StateObject private var messagingVM = MessagingViewModel.shared
    @StateObject private var followService = FollowService.shared

    var body: some View {
        TabView {
            TalentHomeFeedView()
                .tabItem { Label(lz("dashboard"), systemImage: "house.fill") }
                .badge(followService.pendingRequests.count > 0 ? followService.pendingRequests.count : 0)
            TalentDiscoveryView()
                .tabItem { Label(lz("discover"), systemImage: "sparkles") }
            CastingCallsView()
                .tabItem { Label(lz("casting"), systemImage: "megaphone.fill") }
            MessagingView()
                .tabItem { Label(lz("messages"), systemImage: "bubble.left.and.bubble.right.fill") }
                .environmentObject(messagingVM)
            MyProfileView()
                .tabItem { Label(lz("my_profile"), systemImage: "person.fill") }
            TalentSettingsView()
                .tabItem { Label(lz("settings"), systemImage: "gearshape.fill") }
        }
        .tint(TSTheme.accent)
        .environmentObject(messagingVM)
        .environmentObject(followService)
        .task {
            if let uid = FirebaseService.shared.currentUserID {
                ApplicationService.shared.startTalentListener(talentID: uid)
            }
            messagingVM.startConversationListener()
        }
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(TSTheme.surfacePrimary)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}

// ═══════════════════════════════════════════════════════
// MARK: - Talent Dashboard
// ═══════════════════════════════════════════════════════
struct TalentDashboardView: View {
    @State private var showViewersPaywall = false
    @State private var showViewersList = false
    @State private var showFollowersList = false
    @State private var showFollowingList = false
    private var viewersUnlocked: Bool { EntitlementManager.shared.isTalentViewersActive }
    @EnvironmentObject private var followService: FollowService

    @StateObject private var store = ProfileStore.shared
    private var profile: TalentProfile { store.talentProfile }
    @State private var trendingProfiles: [TalentProfile] = []
    @State private var viewerCount: Int = 0

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        if !followService.pendingRequests.isEmpty {
                            pendingRequestsSection
                        }
                        if !trendingProfiles.isEmpty {
                            trendingSection
                            Divider().background(TSTheme.border)
                        }
                        followStatsSection
                        Divider().background(TSTheme.border)
                        statsSection
                        TalentAnalyticsSection()
                        profileViewsSection
                        Spacer().frame(height: 80)
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.top, TSTheme.Spacing.lg)
                }
            }
            .navigationTitle(lz("dashboard"))
            .navigationBarTitleDisplayMode(.large)
        }
        .sheet(isPresented: $showViewersPaywall) {
            TalentViewersPaywall(isPresented: $showViewersPaywall, showViewersList: $showViewersList)
        }
        .sheet(isPresented: $showViewersList) {
            ViewersListSheet(viewers: profile.profileViewers, talentID: FirebaseService.shared.currentUserID ?? "")
        }
        .sheet(isPresented: $showFollowersList) {
            FollowListSheet(title: "Followers", talentIds: Array(followService.followers), allTalents: {
                #if DEBUG
                return TalentProfile.mockTalents
                #else
                return []
                #endif
            }(), currentTalent: profile)
        }
        .sheet(isPresented: $showFollowingList) {
            FollowListSheet(title: "Following", talentIds: Array(followService.following), allTalents: {
                #if DEBUG
                return TalentProfile.mockTalents
                #else
                return []
                #endif
            }(), currentTalent: profile)
        }
        .onAppear {
            // viewersUnlocked reads from EntitlementManager directly
            #if DEBUG
            followService.loadMockFollowData(currentId: profile.id, mockTalents: TalentProfile.mockTalents)
            #endif
        }
        .task {
            if trendingProfiles.isEmpty {
                if let (profiles, _) = try? await FirebaseService.shared.fetchTalentProfiles(limit: 20) {
                    trendingProfiles = profiles.sorted { $0.profileViews > $1.profileViews }
                }
            }
            // Fetch real viewer count from Firestore
            if let uid = FirebaseService.shared.currentUserID, !uid.isEmpty {
                let db = FirebaseFirestore.Firestore.firestore()
                let snap = try? await db.collection("users").document(uid)
                    .collection("profileViewers").getDocuments()
                viewerCount = snap?.documents.count ?? 0
                // Fetch daily analytics for charts
                await AnalyticsService.shared.fetchMetrics(for: uid)
            }
        }
    }

    // MARK: - Pending Requests

    private var pendingRequestsSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(lz("follow_requests")).sectionHeader()
            VStack(spacing: TSTheme.Spacing.sm) {
                ForEach(followService.pendingRequests) { request in
                    HStack(spacing: TSTheme.Spacing.md) {
                        ZStack {
                            Circle().fill(TSTheme.accent.opacity(0.15)).frame(width: 44, height: 44)
                            Text(request.fromInitials).font(.system(size: 14, weight: .bold)).foregroundColor(TSTheme.accent)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.fromName).font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary)
                            Text(lz("wants_to_follow")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button { withAnimation { followService.acceptRequest(request) } } label: {
                                Text(lz("accept"))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16).padding(.vertical, 8)
                                    .background(TSTheme.accent)
                                    .cornerRadius(TSTheme.Radius.full)
                                    .fixedSize()
                            }
                            Button { withAnimation { followService.declineRequest(request) } } label: {
                                Text(lz("decline"))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(TSTheme.textSecondary)
                                    .padding(.horizontal, 16).padding(.vertical, 8)
                                    .background(TSTheme.surfaceSecondary)
                                    .cornerRadius(TSTheme.Radius.full)
                                    .fixedSize()
                            }
                        }
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg).stroke(TSTheme.accent.opacity(0.2), lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Follow Stats

    private var followStatsSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(lz("your_network")).sectionHeader()
            HStack(spacing: TSTheme.Spacing.md) {
                Button { showFollowersList = true } label: {
                    VStack(spacing: 4) {
                        Text("\(followService.followersCount())")
                            .font(.system(size: 28, weight: .bold, design: .rounded)).foregroundColor(TSTheme.textPrimary)
                        Text(lz("followers")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity).padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
                }.buttonStyle(.plain)

                Button { showFollowingList = true } label: {
                    VStack(spacing: 4) {
                        Text("\(followService.followingCount())")
                            .font(.system(size: 28, weight: .bold, design: .rounded)).foregroundColor(TSTheme.textPrimary)
                        Text(lz("following")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity).padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
                }.buttonStyle(.plain)
            }
        }
    }

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Label(lz("trending_profiles"), systemImage: "chart.line.uptrend.xyaxis")
                .font(TSTheme.Font.headline)
                .foregroundColor(TSTheme.accent)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TSTheme.Spacing.md) {
                    ForEach(trendingProfiles.filter { $0.id != profile.id }) { talent in
                        TrendingCard(talent: talent, currentTalent: profile)
                    }
                }
            }
        }
    }

    private var statsSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(lz("your_stats")).sectionHeader()
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: TSTheme.Spacing.md) {
                statCard(title: "Profile Views", value: "\(profile.profileViews)", icon: "eye.fill", color: TSTheme.accent)
                statCard(title: "Favorited By", value: "\(profile.favoriteCount)", icon: "heart.fill", color: .pink)
                statCard(title: lz("section_work_history"), value: "\(profile.workHistory.count)", icon: "tv.fill", color: TSTheme.accentSecondary)
                statCard(title: "Profile Score", value: "\(Int(profile.profileCompletionPercentage * 100))%", icon: "checkmark.circle.fill", color: TSTheme.success)
            }
        }
    }

    @ViewBuilder
    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: TSTheme.Spacing.sm) {
            HStack { Image(systemName: icon).foregroundColor(color).font(.system(size: 16)); Spacer() }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(value)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(TSTheme.textPrimary)
                    Text(title)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
            }
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private var profileViewsSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(lz("who_viewed")).sectionHeader()
            if viewersUnlocked {
                Button { showViewersList = true } label: {
                    HStack {
                        Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 20)).foregroundColor(TSTheme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(viewerCount) producers viewed your profile")
                                .font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                            Text(lz("tap_to_see_who")).font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(TSTheme.textTertiary).font(.system(size: 12))
                    }
                    .padding(TSTheme.Spacing.lg)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                }
            } else {
                Button { showViewersPaywall = true } label: {
                    ZStack {
                        VStack(spacing: TSTheme.Spacing.sm) {
                            ForEach(0..<3, id: \.self) { _ in
                                HStack(spacing: 10) {
                                    Circle().fill(TSTheme.surfaceTertiary).frame(width: 36, height: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        RoundedRectangle(cornerRadius: 4).fill(TSTheme.surfaceTertiary).frame(width: 120, height: 10)
                                        RoundedRectangle(cornerRadius: 4).fill(TSTheme.surfaceTertiary).frame(width: 80, height: 8)
                                    }
                                    Spacer()
                                }
                            }
                        }
                        .padding(TSTheme.Spacing.lg)
                        .blur(radius: 6)
                        VStack(spacing: TSTheme.Spacing.sm) {
                            Image(systemName: "lock.fill").font(.system(size: 28)).foregroundColor(TSTheme.accent)
                            Text(lz("see_who_viewed")).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                            Text(lz("one_time_unlock"))
                                .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .background(TSTheme.accent.opacity(0.15))
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg).stroke(TSTheme.accent.opacity(0.3), lineWidth: 1))
                }
            }
        }
    }
}

// MARK: - Trending Card
struct TrendingCard: View {
    let talent: TalentProfile
    let currentTalent: TalentProfile
    @EnvironmentObject private var followService: FollowService
    @EnvironmentObject private var messagingVM: MessagingViewModel
    @State private var showProfile = false

    var body: some View {
        Button { showProfile = true } label: {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                ZStack(alignment: .topTrailing) {
                    // Fotoğraf veya avatar
                    ZStack {
                        Circle().fill(talent.fameTier.color.opacity(0.15)).frame(width: 64, height: 64)
                        if followService.isMutual(with: talent.id),
                           let urlStr = talent.profilePhotoURL,
                           !urlStr.hasPrefix("local://"),
                           let url = URL(string: urlStr),
                           url.scheme == "http" || url.scheme == "https" {
                            AsyncImage(url: url) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFill().frame(width: 64, height: 64).clipShape(Circle())
                                } else {
                                    Text(talent.avatarInitials).font(.system(size: 18, weight: .bold)).foregroundColor(talent.fameTier.color)
                                }
                            }
                        } else {
                            Text(talent.avatarInitials).font(.system(size: 18, weight: .bold)).foregroundColor(talent.fameTier.color)
                        }
                    }
                    // Mutual badge
                    if followService.isMutual(with: talent.id) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 10)).foregroundColor(.white)
                            .padding(4).background(TSTheme.accent).clipShape(Circle())
                    }
                }
                Text(talent.fullName).font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary).lineLimit(1)
                Text("\(talent.profileViews) views").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            }
            .padding(TSTheme.Spacing.md).frame(width: 110)
            .background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showProfile) {
            TalentPublicProfileView(talent: talent, currentTalent: currentTalent)
                .environmentObject(followService)
                .environmentObject(messagingVM)
        }
    }
}

// MARK: - Follow List Sheet

struct FollowListSheet: View {
    let title: String
    let talentIds: [String]
    let allTalents: [TalentProfile]
    let currentTalent: TalentProfile
    @EnvironmentObject private var followService: FollowService
    @EnvironmentObject private var messagingVM: MessagingViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTalent: TalentProfile?
    @State private var loadedTalents: [TalentProfile] = []

    private var resolvedTalents: [TalentProfile] {
        let source = allTalents.isEmpty ? loadedTalents : allTalents
        return source.filter { talentIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if resolvedTalents.isEmpty {
                    VStack(spacing: TSTheme.Spacing.lg) {
                        Spacer()
                        Image(systemName: "person.2").font(.system(size: 44)).foregroundColor(TSTheme.textTertiary)
                        Text(String(format: lz("no_item_yet"), title)).font(TSTheme.Font.title2).foregroundColor(TSTheme.textSecondary)
                        Spacer()
                    }
                } else {
                    List {
                        ForEach(resolvedTalents) { talent in
                            Button { selectedTalent = talent } label: {
                                HStack(spacing: TSTheme.Spacing.md) {
                                    ZStack {
                                        Circle().fill(talent.fameTier.color.opacity(0.15)).frame(width: 48, height: 48)
                                        if followService.isMutual(with: talent.id),
                                           let urlStr = talent.profilePhotoURL,
                                           let url = URL(string: urlStr), url.isSafe {
                                            AsyncImage(url: url) { phase in
                                                if case .success(let img) = phase {
                                                    img.resizable().scaledToFill().frame(width: 48, height: 48).clipShape(Circle())
                                                } else {
                                                    Text(talent.avatarInitials).font(.system(size: 16, weight: .bold)).foregroundColor(talent.fameTier.color)
                                                }
                                            }
                                        } else {
                                            Text(talent.avatarInitials).font(.system(size: 16, weight: .bold)).foregroundColor(talent.fameTier.color)
                                        }
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(talent.fullName).font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary)
                                        if !talent.cityOfResidence.isEmpty {
                                            Text(talent.cityOfResidence).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                                        }
                                    }
                                    Spacer()
                                    HStack(spacing: 6) {
                                        Text(talent.fameTier.localizedName)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(talent.fameTier.color)
                                            .padding(.horizontal, 8).padding(.vertical, 4)
                                            .background(talent.fameTier.color.opacity(0.12))
                                            .cornerRadius(TSTheme.Radius.full)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11))
                                            .foregroundColor(TSTheme.textTertiary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(TSTheme.surfacePrimary)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary).font(.system(size: 20))
                    }
                }
            }
        }
        .sheet(item: $selectedTalent) { talent in
            TalentPublicProfileView(talent: talent, currentTalent: currentTalent)
                .environmentObject(followService)
                .environmentObject(messagingVM)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            if allTalents.isEmpty, !talentIds.isEmpty {
                if let (profiles, _) = try? await FirebaseService.shared.fetchTalentProfiles(limit: 50) {
                    loadedTalents = profiles
                }
            }
        }
    }
}

// MARK: - Viewers List
struct ViewersListSheet: View {
    let viewers: [ProfileViewEntry]
    let talentID: String
    @Environment(\.dismiss) private var dismiss
    @State private var loadedViewers: [ProfileViewEntry] = []
    @State private var didLoad = false

    private var displayViewers: [ProfileViewEntry] {
        if !loadedViewers.isEmpty { return loadedViewers }
        return viewers
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if displayViewers.isEmpty {
                    VStack(spacing: TSTheme.Spacing.lg) {
                        Spacer()
                        Image(systemName: "eye.slash").font(.system(size: 44)).foregroundColor(TSTheme.textTertiary)
                        Text(lz("no_viewers_yet")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textSecondary)
                        Spacer()
                    }
                } else {
                    List {
                        ForEach(displayViewers) { viewer in
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(TSTheme.accent.opacity(0.15)).frame(width: 44, height: 44)
                                    Text(String(viewer.viewerName.prefix(1))).font(.system(size: 18, weight: .bold)).foregroundColor(TSTheme.accent)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(viewer.viewerName).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                                    if !viewer.viewerCompany.isEmpty {
                                        Text(viewer.viewerCompany).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                                    }
                                    Text(viewer.viewedAt.relativeFormatted).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                }
                                Spacer()
                            }
                            .listRowBackground(TSTheme.surfacePrimary)
                            .listRowSeparatorTint(TSTheme.border)
                        }
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(lz("profile_viewers")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }.foregroundColor(TSTheme.accent)
                }
            }
            .task {
                guard !didLoad, !talentID.isEmpty else { return }
                didLoad = true
                do {
                    let db = FirebaseFirestore.Firestore.firestore()
                    let snapshot = try await db.collection("users").document(talentID)
                        .collection("profileViewers")
                        .order(by: "viewedAt", descending: true)
                        .limit(to: 50)
                        .getDocuments()
                    let fetched: [ProfileViewEntry] = snapshot.documents.compactMap { doc in
                        let data = doc.data()
                        let viewerId = data["viewerId"] as? String ?? doc.documentID
                        let viewerName = data["viewerName"] as? String ?? ""
                        let viewerTypeStr = data["viewerType"] as? String ?? "producer"
                        let viewerType = UserType(rawValue: viewerTypeStr) ?? .producer
                        let viewerCompany = data["viewerCompany"] as? String ?? ""
                        let viewedAt = (data["viewedAt"] as? FirebaseFirestore.Timestamp)?.dateValue() ?? Date()
                        return ProfileViewEntry(
                            id: doc.documentID,
                            viewerId: viewerId,
                            viewerName: viewerName,
                            viewerType: viewerType,
                            viewedAt: viewedAt,
                            viewerCompany: viewerCompany
                        )
                    }
                    if !fetched.isEmpty { loadedViewers = fetched }
                } catch {
                    print("⚠️ [Viewers] Firestore fetch failed: \(error.localizedDescription)")
                }
            }
        }
    }
}

extension Date {
    var relativeFormatted: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: self, relativeTo: Date())
    }
}

// ═══════════════════════════════════════════════════════
// MARK: - My Profile
// ═══════════════════════════════════════════════════════
struct MyProfileView: View {
    @StateObject private var store        = ProfileStore.shared
    @StateObject private var appService   = ApplicationService.shared
    @State private var showEditSheet      = false
    @State private var showSelfTape       = false
    @State private var showSelfTapePlayer = false

    // Convenience alias — reads from shared store
    private var profile: TalentProfile { store.talentProfile }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        profileHeader
                        statsRow

                        // ── Self Tape Story card ────────────────────────
                        selfTapeCard

                        if !profile.bio.isEmpty {
                            profileSection(lz("section_about")) {
                                Text(profile.bio)
                                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
                            }
                        }
                        if !profile.workHistory.isEmpty {
                            profileSection(lz("section_credits")) {
                                VStack(spacing: TSTheme.Spacing.sm) {
                                    ForEach(profile.recentWork) { work in workRow(work) }
                                }
                            }
                        }
                        if !profile.skills.isEmpty {
                            profileSection(lz("section_skills")) {
                                ChipGrid {
                                    ForEach(profile.skills) { skill in
                                        Text(skill.name).font(TSTheme.Font.micro).foregroundColor(TSTheme.accent)
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(TSTheme.accent.opacity(0.1)).cornerRadius(TSTheme.Radius.full)
                                    }
                                }
                                .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
                            }
                        }
                        profileSection(lz("section_travel")) {
                            VStack(spacing: TSTheme.Spacing.sm) {
                                if let country = CountryEntry.find(code: profile.countryCode) {
                                    infoRow("\(country.flag) \(country.name)", label: "Citizenship")
                                }
                                if let us = profile.usVisa { infoRow("🇺🇸 \(us.type)", label: "US Visa") }
                                if let eu = profile.europeanVisa { infoRow("🇪🇺 \(eu.type)", label: "EU Visa") }
                                infoRow(profile.willingToTravel ? "✓ Willing to travel" : "✗ Not traveling", label: "")
                            }
                            .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
                        }

                        // My Applications
                        NavigationLink(destination: TalentMyApplicationsView(talentID: FirebaseService.shared.currentUserID ?? "")) {
                            HStack {
                                Image(systemName: "doc.text.fill")
                                    .foregroundColor(TSTheme.accent)
                                    .frame(width: 28)
                                Text(lz("my_applications"))
                                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                let count = appService.applications(byTalent: FirebaseService.shared.currentUserID ?? "").count
                                if count > 0 {
                                    Text("\(count)")
                                        .font(TSTheme.Font.caption).foregroundColor(.white)
                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(TSTheme.accent).cornerRadius(TSTheme.Radius.full)
                                }
                                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
                            }
                            .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
                        }

                        Spacer().frame(height: 80)
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                }
            }
            .navigationTitle(lz("my_profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showEditSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "pencil")
                            Text(lz("edit"))
                        }
                        .foregroundColor(TSTheme.accent)
                    }
                }
            }
        }
        .sheet(isPresented: $showEditSheet) {
            ProfileEditSheet(profile: $store.talentProfile)
        }
        .task {
            await store.loadFromFirestore()
        }
    }

    private var selfTapeCard: some View {
        HStack(spacing: 14) {
            // ── Ring: tap to PLAY ──────────────────────────────────────
            Button {
                if profile.selfTapeVideoURL != nil {
                    showSelfTapePlayer = true
                } else {
                    showSelfTape = true
                }
            } label: {
                SelfTapeStoryRing(
                    talent: profile,
                    size: 54,
                    hasVideo: profile.selfTapeVideoURL != nil,
                    ringWidth: 3.5,
                    isViewed: false
                )
            }

            // ── Right side: tap to upload/edit ─────────────────────────
            Button { showSelfTape = true } label: {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lz("self_tape_nav_title"))
                            .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                        Text(profile.selfTapeVideoURL != nil
                             ? lz("self_tape_uploaded")
                             : lz("self_tape_desc_short"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(profile.selfTapeVideoURL != nil ? TSTheme.success : TSTheme.textTertiary)
                            .lineLimit(2)
                        if profile.selfTapeViewCount > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "eye.fill").font(.system(size: 9))
                                Text("\(profile.selfTapeViewCount) " + lz("total_views"))
                                    .font(TSTheme.Font.micro)
                            }
                            .foregroundColor(TSTheme.accent)
                        }
                    }
                    Spacer()
                    Image(systemName: profile.selfTapeVideoURL != nil ? "arrow.triangle.2.circlepath" : "plus.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(TSTheme.accent)
                }
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(profile.selfTapeVideoURL != nil ? TSTheme.accent.opacity(0.07) : TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
            .stroke(profile.selfTapeVideoURL != nil ? TSTheme.accent.opacity(0.2) : TSTheme.border, lineWidth: 0.5))
        .sheet(isPresented: $showSelfTape) {
            SelfTapeUploadSheet(
                currentVideoURL: Binding(
                    get: { store.talentProfile.selfTapeVideoURL },
                    set: { newURL in
                        var updated = store.talentProfile
                        updated.selfTapeVideoURL = newURL
                        Task { await store.update(updated) }
                    }
                ),
                uploadedAt: Binding(
                    get: { store.talentProfile.selfTapeUploadedAt },
                    set: { newDate in
                        var updated = store.talentProfile
                        updated.selfTapeUploadedAt = newDate
                        Task { await store.update(updated) }
                    }
                ),
                talent: profile
            )
        }
        .fullScreenCover(isPresented: $showSelfTapePlayer) {
            if let url = profile.selfTapeVideoURL {
                SelfTapePlayerView(videoURL: url, talent: profile)
            }
        }
        .moderationRejectionAlert(service: ContentModerationService.shared) {
            showSelfTape = true
        }
    }

    private var profileHeader: some View {
        VStack(spacing: TSTheme.Spacing.md) {
            ZStack {
                Circle().fill(TSTheme.surfaceSecondary).frame(width: 90, height: 90)
                    .overlay(Circle().stroke(TSTheme.accent.opacity(0.3), lineWidth: 1.5))
                if let urlStr = profile.profilePhotoURL,
                   let url = URL(string: urlStr), url.isSafe {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            Image(systemName: "person.fill").font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                        }
                    }
                    .frame(width: 90, height: 90)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.fill").font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                }
            }
            VStack(spacing: 4) {
                Text(profile.fullName).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                // Sahne adı varsa göster
                if let stageName = profile.stageName, !stageName.isEmpty {
                    Text("\(stageName)")
                        .font(TSTheme.Font.callout)
                        .foregroundColor(TSTheme.accent)
                        .italic()
                }
                if !profile.headline.isEmpty {
                    Text(profile.headline).font(TSTheme.Font.callout).foregroundColor(TSTheme.textSecondary)
                }
                HStack(spacing: 8) {
                    Circle().fill(profile.availability.color).frame(width: 7, height: 7)
                    Text(profile.availability.localizedName).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                    if profile.isVerified {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 11))
                            Text(lz("verified"))
                        }.font(TSTheme.Font.caption).foregroundColor(TSTheme.success)
                    }
                    if !profile.isProfileVisible {
                        HStack(spacing: 3) {
                            Image(systemName: "eye.slash.fill").font(.system(size: 11))
                            Text(lz("hidden"))
                        }.font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, TSTheme.Spacing.lg)
    }

    // Followers yerine: Favorited By (sayı), Credits, Views
    private var statsRow: some View {
        HStack {
            Spacer()
            statItem("\(profile.favoriteCount)", label: "Favorited")
            Divider().frame(height: 30).background(TSTheme.border)
            statItem("\(profile.workHistory.count)", label: "Credits")
            Divider().frame(height: 30).background(TSTheme.border)
            statItem("\(profile.profileViews)", label: "Views")
            Spacer()
        }
        .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
    }

    @ViewBuilder
    private func statItem(_ value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundColor(TSTheme.textPrimary)
            Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func profileSection<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(title).sectionHeader().padding(.leading, 4)
            content()
        }
    }

    @ViewBuilder
    private func workRow(_ work: WorkHistoryEntry) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(TSTheme.accent.opacity(0.1)).frame(width: 32, height: 32)
                Image(systemName: work.participationRole.icon).font(.system(size: 13)).foregroundColor(TSTheme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(work.showName).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                HStack(spacing: 4) {
                    Text(work.participationRole.localizedName).font(TSTheme.Font.micro).foregroundColor(TSTheme.accent)
                    Text("·").foregroundColor(TSTheme.textTertiary)
                    Text(work.network.rawValue).font(TSTheme.Font.micro).foregroundColor(TSTheme.textSecondary)
                    Text("·").foregroundColor(TSTheme.textTertiary)
                    Text(String(work.year)).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                }
            }
            Spacer()
        }
    }

    @ViewBuilder
    private func infoRow(_ value: String, label: String) -> some View {
        HStack {
            if !label.isEmpty {
                Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary).frame(width: 80, alignment: .leading)
            }
            Text(value).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
            Spacer()
        }
    }
}

// MARK: - Profile Edit Sheet
struct ProfileEditSheet: View {
    @Binding var profile: TalentProfile
    @Environment(\.dismiss) private var dismiss
    @StateObject private var payment = PaymentService.shared
    @State private var ep: TalentProfile           // edited copy
    @State private var tab = 0
    @State private var showMediaPaywall    = false
    @State private var photoPickerItem: PhotosPickerItem? = nil
    @State private var profilePhotoImage: UIImage? = nil
    @State private var previousPhotoURL: String? = nil
    @State private var isSaving            = false
    @State private var saveError: String?  = nil
    @State private var newLangProf: LanguageProficiency = .conversational
    @State private var newLangToAdd: Language = .english
    @State private var newWorkTitle = ""; @State private var newWorkRole = ""
    @State private var newWorkYear = Calendar.current.component(.year, from: Date())
    @State private var newWorkType: ShowParticipationRole = .contestant

    private let tabs = ["Basic","Physical","Persona","Shows","Languages","Media","Social","Work"]

    init(profile: Binding<TalentProfile>) {
        _profile = profile
        _ep = State(initialValue: profile.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    // Tab bar
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(tabs.indices, id: \.self) { i in
                                Button { withAnimation { tab = i } } label: {
                                    Text(tabs[i])
                                        .font(.system(size: 13, weight: tab == i ? .semibold : .regular))
                                        .foregroundColor(tab == i ? .white : TSTheme.textSecondary)
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(tab == i ? TSTheme.accent : TSTheme.surfacePrimary)
                                        .cornerRadius(TSTheme.Radius.full)
                                }
                            }
                        }.padding(.horizontal, TSTheme.Spacing.lg).padding(.vertical, 10)
                    }
                    Divider().background(TSTheme.border)

                    Form {
                        switch tab {
                        case 0: basicTab
                        case 1: physicalTab
                        case 2: personaTab
                        case 3: showsTab
                        case 4: languagesTab
                        case 5: mediaTab
                        case 6: socialTab
                        default: workTab
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button(lz("done")) { hideKeyboard() }
                                .foregroundColor(TSTheme.accent)
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
            .navigationTitle(lz("profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(lz("cancel")) { dismiss() }.foregroundColor(TSTheme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            isSaving = true
                            var updated = ep
                            // Upload profile photo if a new one was picked
                            if let img = profilePhotoImage {
                                guard let uid = FirebaseService.shared.currentUserID else {
                                    saveError = "Not signed in. Please sign out and try again."
                                    // Restore previous photo URL on failure
                                    if updated.profilePhotoURL == nil, let prev = previousPhotoURL {
                                        ep.profilePhotoURL = prev
                                    }
                                    isSaving = false
                                    return
                                }
                                do {
                                    let url = try await MediaUploadService.shared.uploadProfilePhoto(
                                        userId: uid, image: img
                                    )
                                    updated.profilePhotoURL = url
                                } catch {
                                    // Upload failed — restore previous photo URL
                                    if let prev = previousPhotoURL {
                                        ep.profilePhotoURL = prev
                                        updated.profilePhotoURL = prev
                                    }
                                    saveError = error.localizedDescription
                                    isSaving = false
                                    return
                                }
                            }
                            // updateAndSync: UserDefaults (instant) + Firestore (async)
                            ProfileStore.shared.updateAndSync(updated)
                            profile = updated
                            isSaving = false
                            dismiss()
                        }
                    } label: {
                        if isSaving {
                            ProgressView().tint(TSTheme.accent)
                        } else {
                            Text("Save").foregroundColor(TSTheme.accent).fontWeight(.semibold)
                        }
                    }
                    .disabled(isSaving)
                }
            }
        }
        .sheet(isPresented: $showMediaPaywall) { TalentMediaPaywallSheet(isPresented: $showMediaPaywall) }
    }

    // MARK: Basic
    @ViewBuilder var basicTab: some View {
        // ── Profile Photo ──────────────────────────────────────────────────
        Section("PROFILE PHOTO") {
            HStack(spacing: 16) {
                // Current photo preview
                Group {
                    if let urlStr = ep.profilePhotoURL,
                       !urlStr.hasPrefix("local://"),
                       let url = URL(string: urlStr) {
                        AsyncImage(url: url) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                Circle().fill(TSTheme.surfaceSecondary)
                                    .overlay(Image(systemName: "person.fill")
                                        .foregroundColor(TSTheme.textTertiary))
                            }
                        }
                    } else if let img = profilePhotoImage {
                        Image(uiImage: img).resizable().scaledToFill()
                    } else {
                        Circle().fill(TSTheme.surfaceSecondary)
                            .overlay(Image(systemName: "person.fill")
                                .foregroundColor(TSTheme.textTertiary).font(.system(size: 28)))
                    }
                }
                .frame(width: 72, height: 72)
                .clipShape(Circle())
                .overlay(Circle().stroke(TSTheme.accent.opacity(0.3), lineWidth: 1.5))

                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(selection: $photoPickerItem, matching: .images) {
                        Label("Change Photo", systemImage: "camera.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(TSTheme.accent)
                    }
                    if ep.profilePhotoURL != nil {
                        Button(role: .destructive) {
                            previousPhotoURL = nil  // intentional removal — don't restore
                            ep.profilePhotoURL = nil
                            profilePhotoImage = nil
                        } label: {
                            Label("Remove Photo", systemImage: "trash")
                                .font(.system(size: 13))
                                .foregroundColor(TSTheme.danger)
                        }
                    }
                }
            }
            .padding(.vertical, 6)
            .onChange(of: photoPickerItem) { _, item in
                Task {
                    guard let item else { return }
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let uiImg = UIImage(data: data) {
                        // Save current URL so we can restore on upload failure
                        if previousPhotoURL == nil {
                            previousPhotoURL = ep.profilePhotoURL
                        }
                        profilePhotoImage = uiImg
                        // Don't set local:// — real URL will be assigned on Save
                        ep.profilePhotoURL = nil   // clear stale URL while new pending
                    }
                }
            }
        }.listRowBackground(TSTheme.surfacePrimary)

        Section(lz("section_name")) {
            TextField("First Name", text: $ep.firstName)
            TextField("Last Name", text: $ep.lastName)
            TextField("Stage / Screen Name (optional)", text: Binding(
                get: { ep.stageName ?? "" }, set: { ep.stageName = $0.isEmpty ? nil : $0 }))
        }.listRowBackground(TSTheme.surfacePrimary)
        Section("HEADLINE & BIO") {
            TextField("One sentence about you for producers", text: $ep.headline)
            TextEditor(text: $ep.bio).frame(minHeight: 120).scrollContentBackground(.hidden)
        }.listRowBackground(TSTheme.surfacePrimary)
        Section("STATUS") {
            Picker("Availability", selection: $ep.availability) {
                ForEach(AvailabilityStatus.allCases) { s in Text(s.localizedName).tag(s) }
            }
            Toggle("Willing to Travel", isOn: $ep.willingToTravel).tint(TSTheme.accent)
            Toggle("Willing to Relocate", isOn: $ep.willingToRelocate).tint(TSTheme.accent)
            Toggle("Previous Reality TV Experience", isOn: $ep.hasPreviousRealityExperience).tint(TSTheme.accent)
        }.listRowBackground(TSTheme.surfacePrimary)
    }

    // MARK: Physical
    @ViewBuilder var physicalTab: some View {
        Section("IDENTITY") {
            Picker("Gender", selection: $ep.gender) {
                ForEach(Gender.allCases) { g in Text(g.rawValue).tag(g) }
            }
            Picker("Ethnicity", selection: $ep.ethnicity) {
                ForEach(Ethnicity.allCases) { e in Text(e.rawValue).tag(e) }
            }
        }.listRowBackground(TSTheme.surfacePrimary)
        Section("MEASUREMENTS") {
            HStack { Text(lz("height")); Spacer(); Text("\(ep.heightCm) cm").foregroundColor(TSTheme.textTertiary) }
            Slider(value: Binding(get: { Double(ep.heightCm) }, set: { ep.heightCm = Int($0) }), in: 140...220, step: 1).tint(TSTheme.accent)
            HStack { Text("Weight"); Spacer(); Text(String(format: "%.0f kg", ep.weightKg)).foregroundColor(TSTheme.textTertiary) }
            Slider(value: $ep.weightKg, in: 40...160, step: 1).tint(TSTheme.accent)
            TextField("Shoe Size", text: $ep.shoeSize).keyboardType(.decimalPad)
            TextField("Chest Size (cm)", text: $ep.chestSize).keyboardType(.decimalPad)
            TextField("Waist Size (cm)", text: $ep.waistSize).keyboardType(.decimalPad)
        }.listRowBackground(TSTheme.surfacePrimary)
        Section("APPEARANCE") {
            Picker("Eye Color", selection: $ep.eyeColor) { ForEach(EyeColor.allCases) { Text($0.localizedName).tag($0) } }
            Picker("Hair Color", selection: $ep.hairColor) { ForEach(HairColor.allCases) { Text($0.localizedName).tag($0) } }
            Picker("Body Type", selection: $ep.bodyType) { ForEach(BodyType.allCases) { Text($0.localizedName).tag($0) } }
            Picker("Fitness Level", selection: $ep.fitnessLevel) { ForEach(FitnessLevel.allCases) { Text($0.localizedName).tag($0) } }
        }.listRowBackground(TSTheme.surfacePrimary)
    }

    // MARK: Persona
    @ViewBuilder var personaTab: some View {
        Section {
            Text("Choose up to 3 that describe how you come across on camera.")
                .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            ForEach(Archetype.allCases) { arch in
                ArchetypeRow(
                    arch: arch,
                    isSelected: ep.archetypes.contains(arch),
                    onTap: {
                        if ep.archetypes.contains(arch) {
                            ep.archetypes.removeAll { $0 == arch }
                        } else if ep.archetypes.count < 3 {
                            ep.archetypes.append(arch)
                        }
                    }
                )
            }
        } header: { Text(lz("on_screen_persona")).sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)

        let pSuggestions = ["Outgoing","Competitive","Funny","Adventurous","Dramatic","Calm","Strategic","Emotional","Charismatic","Unpredictable","Loyal","Flirtatious","Stubborn","Kind-hearted","Ambitious"]
        Section {
            ForEach(ep.personalityTags, id: \.self) { tag in
                HStack {
                    Text(tag).foregroundColor(TSTheme.textPrimary); Spacer()
                    Button { ep.personalityTags.removeAll { $0 == tag } } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(pSuggestions.filter { !ep.personalityTags.contains($0) }.prefix(8), id: \.self) { tag in
                        Button { ep.personalityTags.append(tag) } label: {
                            Label(tag, systemImage: "plus").font(.system(size: 12))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.full)
                                .foregroundColor(TSTheme.textSecondary)
                        }
                    }
                }
            }
        } header: { Text(lz("personality_tags")).sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)

        let sSuggestions = ["Singing","Dancing","Cooking","Martial Arts","Swimming","Climbing","Surfing","Improv Comedy","Card Games","Archery","Horse Riding","Parkour","Yoga"]
        Section {
            ForEach(ep.skills.map { $0.name }, id: \.self) { name in
                HStack {
                    Text(name).foregroundColor(TSTheme.textPrimary); Spacer()
                    Button { ep.skills.removeAll { $0.name == name } } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(sSuggestions.filter { s in !ep.skills.contains(where: { $0.name == s }) }.prefix(8), id: \.self) { tag in
                        Button {
                            ep.skills.append(TalentSkill(category: .other, name: tag))
                        } label: {
                            Label(tag, systemImage: "plus").font(.system(size: 12))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.full)
                                .foregroundColor(TSTheme.textSecondary)
                        }
                    }
                }
            }
        } header: { Text(lz("special_abilities")).sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)
    }

    // MARK: Shows
    @ViewBuilder var showsTab: some View {
        Section {
            Text("Which show types do you want to appear in?")
                .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            ForEach(RealityShowGenre.allCases) { genre in
                let sel = ep.preferredGenres.contains(genre)
                Button {
                    if sel { ep.preferredGenres.removeAll { $0 == genre } }
                    else { ep.preferredGenres.append(genre) }
                } label: {
                    HStack {
                        ZStack {
                            Circle().fill(genre.color.opacity(0.12)).frame(width: 32, height: 32)
                            Image(systemName: genre.icon).font(.system(size: 13)).foregroundColor(genre.color)
                        }
                        Text(genre.localizedName).foregroundColor(TSTheme.textPrimary)
                        Spacer()
                        if sel { Image(systemName: "checkmark").foregroundColor(genre.color).fontWeight(.semibold) }
                    }
                }
            }
        } header: { Text(lz("preferred_genres")).sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)
    }

    // MARK: Languages
    @ViewBuilder var languagesTab: some View {
        Section {
            ForEach(ep.languages) { lang in
                HStack {
                    Text(lang.language.flag)
                    Text(lang.language.rawValue).foregroundColor(TSTheme.textPrimary)
                    Spacer()
                    Text(lang.proficiency.localizedName).font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(TSTheme.accent.opacity(0.1)).cornerRadius(TSTheme.Radius.full)
                }
            }
            .onDelete { ep.languages.remove(atOffsets: $0) }
        } header: { Text(lz("my_languages")).sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)

        Section {
            Picker("Language", selection: $newLangToAdd) {
                ForEach(Language.allCases) { l in Text("\(l.flag) \(l.rawValue)").tag(l) }
            }
            Picker("Proficiency", selection: $newLangProf) {
                ForEach(LanguageProficiency.allCases, id: \.self) { p in Text(p.rawValue).tag(p) }
            }
            Button("Add Language") {
                if !ep.languages.contains(where: { $0.language == newLangToAdd }) {
                    ep.languages.append(LanguageSkill(language: newLangToAdd, proficiency: newLangProf))
                }
            }.foregroundColor(TSTheme.accent)
        } header: { Text("ADD LANGUAGE").sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)
    }

    // MARK: Media (free for all talents)
    @ViewBuilder var mediaTab: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "photo.stack.fill").foregroundStyle(TSTheme.accentGradient)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Media Uploads").font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                    Text("Photos & videos are free for all talents").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                }
            }
        }.listRowBackground(TSTheme.surfacePrimary)

        Section("HEADSHOTS (up to 6)") {
            if ep.headshotURLs.isEmpty {
                Label("No headshots uploaded", systemImage: "photo.on.rectangle.angled")
                    .foregroundColor(TSTheme.textTertiary)
            } else {
                ForEach(ep.headshotURLs, id: \.self) { url in
                    Label(url.components(separatedBy: "/").last ?? url, systemImage: "photo.fill")
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                }
                .onDelete { ep.headshotURLs.remove(atOffsets: $0) }
            }
            if ep.headshotURLs.count < 6 {
                PhotoPickerButton(
                    imageURL: Binding(
                        get: { nil },
                        set: { if let url = $0 { ep.headshotURLs.append(url) } }
                    ),
                    placeholder: "Add Headshot"
                )
            }
        }.listRowBackground(TSTheme.surfacePrimary)

        Section("SELF TAPE") {
            SelfTapeProfileRow(videoURL: $ep.selfTapeVideoURL, uploadedAt: $ep.selfTapeUploadedAt)
        }.listRowBackground(TSTheme.surfacePrimary)

        Section("RESUME") {
            if let r = ep.resumeURL, !r.isEmpty {
                HStack {
                    Label("Resume on file", systemImage: "doc.text.fill").foregroundColor(TSTheme.success)
                    Spacer()
                    Button { ep.resumeURL = nil } label: {
                        Image(systemName: "trash").foregroundColor(TSTheme.danger)
                    }
                }
            } else {
                Button { } label: {
                    Label("Upload Resume (PDF)", systemImage: "plus.circle.fill").foregroundColor(TSTheme.accent)
                }
            }
        }.listRowBackground(TSTheme.surfacePrimary)
    }



    // MARK: Social
    @ViewBuilder var socialTab: some View {
        Section("HANDLES") {
            HStack {
                Image(systemName: "camera.fill").foregroundColor(Color(red: 0.85, green: 0.19, blue: 0.46)).frame(width: 20)
                TextField("Instagram", text: Binding(get: { ep.socialStats.instagramHandle ?? "" }, set: { ep.socialStats.instagramHandle = $0.isEmpty ? nil : $0 })).autocapitalization(.none)
            }
            HStack {
                Image(systemName: "music.note").foregroundColor(.primary).frame(width: 20)
                TextField("TikTok", text: Binding(get: { ep.socialStats.tiktokHandle ?? "" }, set: { ep.socialStats.tiktokHandle = $0.isEmpty ? nil : $0 })).autocapitalization(.none)
            }
            HStack {
                Image(systemName: "play.rectangle.fill").foregroundColor(.red).frame(width: 20)
                TextField("YouTube", text: Binding(get: { ep.socialStats.youtubeHandle ?? "" }, set: { ep.socialStats.youtubeHandle = $0.isEmpty ? nil : $0 })).autocapitalization(.none)
            }
        }.listRowBackground(TSTheme.surfacePrimary)
        Section("FOLLOWERS") {
            followerRow("Instagram", value: $ep.socialStats.instagramFollowers)
            followerRow("TikTok", value: $ep.socialStats.tiktokFollowers)
            followerRow("YouTube Subscribers", value: $ep.socialStats.youtubeSubscribers)
        }.listRowBackground(TSTheme.surfacePrimary)
        Section { Text("Follower counts determine your Fame Tier shown to producers.").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary) }
            .listRowBackground(TSTheme.info.opacity(0.08))
    }

    @ViewBuilder
    private func followerRow(_ label: String, value: Binding<Int>) -> some View {
        HStack {
            Text(label).foregroundColor(TSTheme.textSecondary)
            Spacer()
            TextField("0", value: value, format: .number).keyboardType(.numberPad)
                .multilineTextAlignment(.trailing).foregroundColor(TSTheme.textPrimary).frame(width: 100)
        }
    }

    // MARK: Work History
    @ViewBuilder var workTab: some View {
        Section {
            if ep.workHistory.isEmpty {
                Text(lz("no_work_history")).foregroundColor(TSTheme.textTertiary).font(TSTheme.Font.body)
            } else {
                ForEach(ep.workHistory) { w in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.projectTitle).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                        Text("\(w.participationRole.localizedName) · \(w.network.rawValue) · \(String(w.year))")
                            .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }
                }
                .onDelete { ep.workHistory.remove(atOffsets: $0) }
            }
        } header: { Text(lz("history")).sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)

        Section {
            TextField("Show / Project name", text: $newWorkTitle)
            Picker("Role", selection: $newWorkType) {
                ForEach(ShowParticipationRole.allCases) { r in Text(r.localizedName).tag(r) }
            }
            TextField("Your role or character", text: $newWorkRole)
            Picker("Year", selection: $newWorkYear) {
                ForEach((1990...Calendar.current.component(.year, from: Date())).reversed(), id: \.self) { Text(String($0)).tag($0) }
            }
            Button("Add Entry") {
                guard !newWorkTitle.isEmpty, !newWorkRole.isEmpty else { return }
                ep.workHistory.append(WorkHistoryEntry(
                    showName: newWorkTitle,
                    participationRole: newWorkType,
                    year: newWorkYear
                ))
                newWorkTitle = ""; newWorkRole = ""
            }.foregroundColor(TSTheme.accent).disabled(newWorkTitle.isEmpty)
        } header: { Text("ADD ENTRY").sectionHeader() }
        .listRowBackground(TSTheme.surfacePrimary)
    }
}


// ═══════════════════════════════════════════════════════
// MARK: - Settings
// ═══════════════════════════════════════════════════════
struct TalentSettingsView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var settings: AppSettings
    @StateObject private var store = ProfileStore.shared
    @State private var showReadMe = false
    @State private var showAccountManagement = false
    @State private var showLanguagePicker = false
    @State private var customLanguage: String = UserDefaults.standard.string(forKey: "customLanguage") ?? ""

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                Form {
                    // Appearance
                    Section {
                        HStack {
                            Label("Theme", systemImage: settings.theme.icon).foregroundColor(TSTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $settings.theme) {
                                ForEach(AppTheme.allCases) { t in
                                    Text(t.displayName).tag(t)
                                }
                            }
                            .tint(TSTheme.accent)
                            .pickerStyle(.menu)
                        }
                        Button { showLanguagePicker = true } label: {
                            HStack {
                                Label(lz("language"), systemImage: "globe").foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Text("\(settings.language.flag) \(settings.language.displayName)")
                                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        if true { // language info
                            HStack(spacing: TSTheme.Spacing.sm) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(TSTheme.info)
                                Text("Language saved. Force-close and reopen the app to apply.")
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textSecondary)
                            }
                            .padding(TSTheme.Spacing.sm)
                            .background(TSTheme.info.opacity(0.1))
                            .cornerRadius(TSTheme.Radius.sm)
                        }
                    } header: { Text(lz("appearance")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // Privacy
                    Section {
                        Toggle(isOn: Binding(
                            get: { store.talentProfile.isProfileVisible },
                            set: { newValue in
                                var p = store.talentProfile
                                p.isProfileVisible = newValue
                                store.updateAndSync(p)
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Label("Show My Profile", systemImage: store.talentProfile.isProfileVisible ? "eye.fill" : "eye.slash.fill")
                                    .foregroundColor(TSTheme.textPrimary)
                                Text(store.talentProfile.isProfileVisible
                                     ? "Producers can discover and view your profile"
                                     : "Your profile is hidden from all searches")
                                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        .tint(TSTheme.accent)
                        // Allow DMs from
                        Picker(selection: Binding(
                            get: { store.privateProfile.allowDMFrom },
                            set: { newValue in
                                store.privateProfile.allowDMFrom = newValue
                                // Also denormalize to public profile
                                var p = store.talentProfile
                                p.allowDMFrom = newValue
                                store.updateAndSync(p)
                                store.savePrivateProfile()
                            }
                        )) {
                            ForEach(AllowDMFrom.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Label("Allow DMs From", systemImage: "bubble.left.and.bubble.right.fill")
                                    .foregroundColor(TSTheme.textPrimary)
                                Text("Who can send you direct messages")
                                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }

                        // Show contact info to
                        Picker(selection: Binding(
                            get: { store.privateProfile.showContactTo },
                            set: { newValue in
                                store.privateProfile.showContactTo = newValue
                                store.savePrivateProfile()
                            }
                        )) {
                            ForEach(ShowContactTo.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Label("Show Contact Info To", systemImage: "phone.fill")
                                    .foregroundColor(TSTheme.textPrimary)
                                Text("Who can see your email and phone")
                                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }

                        // Show exact age
                        Toggle(isOn: Binding(
                            get: { store.privateProfile.showAgeExact },
                            set: { newValue in
                                store.privateProfile.showAgeExact = newValue
                                store.savePrivateProfile()
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Label("Show Exact Age", systemImage: "calendar")
                                    .foregroundColor(TSTheme.textPrimary)
                                Text("If off, shows age range instead (e.g. 25-30)")
                                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        .tint(TSTheme.accent)

                    } header: { Text(lz("privacy")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // Notifications
                    Section {
                        notificationToggle(
                            title: "Messages",
                            subtitle: "When a producer or talent sends you a message",
                            icon: "message.fill",
                            isOn: Binding(
                                get: { NotificationPreferences.shared.messageNotificationsEnabled },
                                set: { NotificationPreferences.shared.messageNotificationsEnabled = $0 }
                            )
                        )
                        notificationToggle(
                            title: "Casting Calls",
                            subtitle: "New casting calls in your preferred genres",
                            icon: "megaphone.fill",
                            isOn: Binding(
                                get: { NotificationPreferences.shared.castingCallNotificationsEnabled },
                                set: { NotificationPreferences.shared.castingCallNotificationsEnabled = $0 }
                            )
                        )
                        if NotificationPreferences.shared.castingCallNotificationsEnabled {
                            notificationToggle(
                                title: "All Genres",
                                subtitle: "Notify for every genre, not just your preferences",
                                icon: "tv.fill",
                                isOn: Binding(
                                    get: { NotificationPreferences.shared.notifyAllGenres },
                                    set: { NotificationPreferences.shared.notifyAllGenres = $0 }
                                )
                            )
                            if !NotificationPreferences.shared.notifyAllGenres {
                                NavigationLink {
                                    GenreNotificationPickerView()
                                } label: {
                                    HStack {
                                        Label("Genre Preferences", systemImage: "slider.horizontal.3")
                                            .foregroundColor(TSTheme.textPrimary)
                                        Spacer()
                                        let count = NotificationPreferences.shared.preferredGenreNotifications.count
                                        Text(count == 0 ? "None" : "\(count) selected")
                                            .font(TSTheme.Font.caption)
                                            .foregroundColor(TSTheme.textTertiary)
                                    }
                                }
                            }
                        }
                        notificationToggle(
                            title: "Profile Views",
                            subtitle: "When a producer views your profile",
                            icon: "eye.fill",
                            isOn: Binding(
                                get: { NotificationPreferences.shared.profileViewedNotificationsEnabled },
                                set: { NotificationPreferences.shared.profileViewedNotificationsEnabled = $0 }
                            )
                        )
                    } header: { Text(lz("notifications")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // About
                    Section {
                        Button { showReadMe = true } label: {
                            Label("How It Works", systemImage: "book.fill").foregroundColor(TSTheme.textPrimary)
                        }
                        Link(destination: URL(string: "https://talentsource.app/privacy")!) {
                            Label(lz("privacy_policy"), systemImage: "hand.raised.fill").foregroundColor(TSTheme.textPrimary)
                        }
                        Link(destination: URL(string: "https://talentsource.app/terms")!) {
                            Label(lz("terms_of_service"), systemImage: "doc.text.fill").foregroundColor(TSTheme.textPrimary)
                        }
                        HStack {
                            Label(lz("version"), systemImage: "info.circle.fill").foregroundColor(TSTheme.textSecondary)
                            Spacer()
                            Text("1.0.0").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                        }
                    } header: { Text(lz("about")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // Account
                    Section {
                        Button {
                            showAccountManagement = true
                        } label: {
                            HStack {
                                Label(lz("account_management"), systemImage: "person.badge.shield.checkmark.fill")
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12))
                                    .foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        Button(role: .destructive) { authVM.signOut() } label: {
                            HStack {
                                Spacer()
                                Label(lz("sign_out"), systemImage: "rectangle.portrait.and.arrow.right").foregroundColor(TSTheme.danger)
                                Spacer()
                            }
                        }
                    }
                    .listRowBackground(TSTheme.surfacePrimary)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(lz("settings"))
            .toolbar { EmptyView() }
        }
        .sheet(isPresented: $showReadMe) { ReadMeSheet() }
        .sheet(isPresented: $showAccountManagement) {
            AccountManagementView().environmentObject(authVM)
        }
        .sheet(isPresented: $showLanguagePicker) {
            LanguagePickerSheet(
                selected: $settings.language,
                customLanguage: $customLanguage,
                onSelect: {
                    
                }
            )
        }
    }
}


// MARK: - Notification Toggle Helper (TalentSettingsView extension)
private extension TalentSettingsView {
    func notificationToggle(title: String, subtitle: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Label(title, systemImage: icon).foregroundColor(TSTheme.textPrimary)
                Text(subtitle).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            }
        }
        .tint(TSTheme.accent)
    }
}

// MARK: - Genre Notification Picker
struct GenreNotificationPickerView: View {
    @StateObject private var prefs = NotificationPreferences.shared

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
            List {
                Section {
                    ForEach(RealityShowGenre.allCases) { genre in
                        Button {
                            if prefs.preferredGenreNotifications.contains(genre) {
                                prefs.preferredGenreNotifications.remove(genre)
                            } else {
                                prefs.preferredGenreNotifications.insert(genre)
                            }
                        } label: {
                            HStack(spacing: TSTheme.Spacing.md) {
                                ZStack {
                                    Circle().fill(genre.color.opacity(0.15)).frame(width: 36, height: 36)
                                    Image(systemName: genre.icon).foregroundColor(genre.color)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(genre.localizedName).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                                    Text(genre.shortName).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                }
                                Spacer()
                                if prefs.preferredGenreNotifications.contains(genre) {
                                    Image(systemName: "bell.fill").foregroundColor(genre.color)
                                } else {
                                    Image(systemName: "bell.slash").foregroundColor(TSTheme.textTertiary.opacity(0.5))
                                }
                            }
                        }
                        .listRowBackground(TSTheme.surfacePrimary)
                    }
                } header: {
                    Text("Notify me when new casting calls drop in these genres")
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary).textCase(nil)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Genre Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }
}


// MARK: - Language Picker Sheet


// MARK: - ReadMe
struct ReadMeSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {
                        rmSection("Welcome to TalentSource", icon: "star.fill") {
                            "TalentSource is a professional casting and talent discovery platform connecting actors, performers, and creatives with producers, directors, and casting agencies."
                        }
                        rmSection("Your Fame Tier", icon: "crown.fill") {
                            "Your fame tier (Undiscovered → Icon) is calculated automatically based on your total social media following and work history credits. You don't set it yourself — this ensures authenticity. Only producers can see your tier."
                        }
                        rmSection("Profile Visibility", icon: "eye.fill") {
                            "You can hide your profile at any time in Settings. While hidden, you will not appear in any producer searches or discovery results."
                        }
                        rmSection("Who Viewed My Profile", icon: "person.crop.circle.badge.checkmark") {
                            "For a one-time fee of $4.99, you can unlock the full list of producers who have viewed your profile. This is permanent — all future views are also included."
                        }
                        rmSection("Favorites", icon: "heart.fill") {
                            "Producers can mark your profile as a favorite. You can see how many people have favorited you, but not who specifically — this keeps things fair and pressure-free."
                        }
                        Spacer().frame(height: 60)
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl).padding(.top, TSTheme.Spacing.xl)
                }
            }
            .navigationTitle("How It Works").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }.foregroundColor(TSTheme.accent)
                }
            }
        }
    }

    @ViewBuilder
    private func rmSection(_ title: String, icon: String, content: () -> String) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Label(title, systemImage: icon).font(TSTheme.Font.headline).foregroundColor(TSTheme.accent)
            Text(content()).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
    }
}

// ═══════════════════════════════════════════════════════
// MARK: - Placeholders
// ═══════════════════════════════════════════════════════
struct ShortlistView: View {
    @EnvironmentObject private var discoveryVM: DiscoveryViewModel
    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if discoveryVM.shortlistedTalents.isEmpty {
                    VStack(spacing: TSTheme.Spacing.lg) {
                        Image(systemName: "heart.slash").font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                        Text(lz("no_shortlist")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textSecondary)
                        Text(lz("no_shortlist_desc")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                    }
                } else {
                    Text("Shortlisted: \(discoveryVM.shortlistedTalents.count)").foregroundColor(TSTheme.textPrimary)
                }
            }
            .navigationTitle("Shortlist")
        }
    }
}


// MARK: - Producer Favorites View (3-tab: Saved, Projects, Recent)

struct ProducerFavoritesView: View {
    @EnvironmentObject private var feedVM: DiscoveryFeedViewModel
    @EnvironmentObject private var payment: PaymentService
    @EnvironmentObject private var authVM: AuthViewModel
    @StateObject private var projectService = ProjectService.shared
    @State private var selectedTab = 0
    @State private var selectedTalent: TalentProfile? = nil
    @State private var favoriteTalents: [TalentProfile] = []
    @State private var favoriteMeta: [String: (tags: [String], notes: String)] = [:]
    @State private var isLoading = true
    @State private var filterTag: String? = nil
    @State private var showProjectPicker = false
    @State private var memberToAdd: TalentProfile? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Segmented picker
                    Picker("", selection: $selectedTab) {
                        Text(lz("saved_tab")).tag(0)
                        Text(lz("projects_tab")).tag(1)
                        Text(lz("recent_tab")).tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.vertical, TSTheme.Spacing.sm)

                    switch selectedTab {
                    case 0: savedTab
                    case 1: projectsTab
                    case 2: recentTab
                    default: EmptyView()
                    }
                }
            }
            .navigationTitle(lz("favorites"))
            .navigationBarTitleDisplayMode(.large)
            .sheet(item: $selectedTalent) { talent in
                TalentDetailView(
                    talent: talent,
                    isShortlisted: feedVM.isShortlisted(talent),
                    onToggleShortlist: { feedVM.toggleShortlist(talent) }
                )
                .environmentObject(payment)
                .environmentObject(authVM)
            }
            .sheet(isPresented: $showProjectPicker) {
                if let talent = memberToAdd {
                    AddToProjectSheet(talent: talent)
                        .environmentObject(projectService)
                }
            }
            .task { await loadFavorites() }
            .task {
                if let uid = FirebaseService.shared.currentUserID {
                    projectService.startListener(producerUID: uid)
                }
            }
        }
    }

    // MARK: - Saved Tab
    @ViewBuilder
    private var savedTab: some View {
        if isLoading {
            ProgressView().tint(TSTheme.accent).frame(maxHeight: .infinity)
        } else if favoriteTalents.isEmpty {
            VStack(spacing: TSTheme.Spacing.lg) {
                Image(systemName: "star.slash.fill")
                    .font(.system(size: 52)).foregroundColor(TSTheme.textTertiary)
                Text(lz("no_favorites"))
                    .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                Text(lz("no_favorites_desc"))
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 40)
            }.frame(maxHeight: .infinity)
        } else {
            // Tag filter chips
            let allTags = Array(Set(favoriteMeta.values.flatMap(\.tags))).sorted()
            if !allTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { filterTag = nil } label: {
                            Text("All")
                                .font(TSTheme.Font.caption)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(filterTag == nil ? TSTheme.accent.opacity(0.2) : TSTheme.surfacePrimary)
                                .foregroundColor(filterTag == nil ? TSTheme.accent : TSTheme.textSecondary)
                                .cornerRadius(TSTheme.Radius.full)
                        }
                        ForEach(allTags, id: \.self) { tag in
                            Button { filterTag = filterTag == tag ? nil : tag } label: {
                                Text(tag)
                                    .font(TSTheme.Font.caption)
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(filterTag == tag ? TSTheme.accent.opacity(0.2) : TSTheme.surfacePrimary)
                                    .foregroundColor(filterTag == tag ? TSTheme.accent : TSTheme.textSecondary)
                                    .cornerRadius(TSTheme.Radius.full)
                            }
                        }
                    }.padding(.horizontal, TSTheme.Spacing.lg)
                }.padding(.vertical, 4)
            }

            let filtered = filterTag == nil ? favoriteTalents : favoriteTalents.filter {
                favoriteMeta[$0.id]?.tags.contains(filterTag!) == true
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { talent in
                        Button { selectedTalent = talent } label: {
                            FavoriteRow(talent: talent) {
                                feedVM.toggleShortlist(talent)
                                favoriteTalents.removeAll { $0.id == talent.id }
                            }
                        }
                        .contextMenu {
                            Button {
                                memberToAdd = talent
                                showProjectPicker = true
                            } label: {
                                Label("Add to Project", systemImage: "folder.badge.plus")
                            }
                        }
                        // Tag pills + notes preview
                        if let meta = favoriteMeta[talent.id], (!meta.tags.isEmpty || !meta.notes.isEmpty) {
                            HStack(spacing: 6) {
                                ForEach(meta.tags, id: \.self) { tag in
                                    Text(tag)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(TSTheme.accent)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(TSTheme.accent.opacity(0.12))
                                        .cornerRadius(TSTheme.Radius.full)
                                }
                                if !meta.notes.isEmpty {
                                    Text(meta.notes)
                                        .font(.system(size: 11))
                                        .foregroundColor(TSTheme.textTertiary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 72)
                            .padding(.bottom, 4)
                        }
                        Divider().padding(.leading, 72)
                    }
                }.padding(.top, 4)
            }
        }
    }

    // MARK: - Projects Tab
    @ViewBuilder
    private var projectsTab: some View {
        if projectService.projects.isEmpty {
            VStack(spacing: TSTheme.Spacing.lg) {
                Image(systemName: "folder")
                    .font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                Text("No Projects Yet")
                    .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                Text("Create a project workspace to organize your talent pipeline.")
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 40)
                NavigationLink {
                    ProjectPipelineView()
                        .environmentObject(projectService)
                        .environmentObject(payment)
                        .environmentObject(authVM)
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("Create Project")
                    }
                    .font(TSTheme.Font.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(TSTheme.accentGradient)
                    .cornerRadius(TSTheme.Radius.lg)
                }
            }.frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: TSTheme.Spacing.md) {
                    NavigationLink {
                        ProjectPipelineView()
                            .environmentObject(projectService)
                            .environmentObject(payment)
                            .environmentObject(authVM)
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent)
                            Text("New Project").font(TSTheme.Font.headline).foregroundColor(TSTheme.accent)
                            Spacer()
                        }
                        .padding(TSTheme.Spacing.md)
                        .background(TSTheme.accent.opacity(0.08))
                        .cornerRadius(TSTheme.Radius.md)
                    }

                    ForEach(projectService.projects.filter { !$0.isArchived }) { project in
                        NavigationLink {
                            ProjectDetailView(project: project)
                                .environmentObject(projectService)
                                .environmentObject(payment)
                                .environmentObject(authVM)
                        } label: {
                            ProjectCard(project: project)
                        }
                    }
                }
                .padding(TSTheme.Spacing.lg)
            }
        }
    }

    // MARK: - Recent Tab
    @ViewBuilder
    private var recentTab: some View {
        if feedVM.recentlyViewedTalents.isEmpty {
            VStack(spacing: TSTheme.Spacing.lg) {
                Image(systemName: "clock")
                    .font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                Text("No Recent Views")
                    .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                Text("Talent profiles you view will appear here.")
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 40)
            }.frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(feedVM.recentlyViewedTalents) { talent in
                        Button { selectedTalent = talent } label: {
                            FavoriteRow(talent: talent) {}
                        }
                        Divider().padding(.leading, 72)
                    }
                }.padding(.top, 4)
            }
        }
    }

    // MARK: - Load

    private func loadFavorites() async {
        guard let uid = FirebaseService.shared.currentUserID else {
            isLoading = false
            return
        }
        let db = FirebaseFirestore.Firestore.firestore()
        do {
            let favSnap = try await db.collection("users").document(uid)
                .collection("favorites").getDocuments()
            let favoriteIDs = favSnap.documents.map(\.documentID)

            // Load metadata (tags, notes)
            var meta: [String: (tags: [String], notes: String)] = [:]
            for doc in favSnap.documents {
                let data = doc.data()
                let tags = data["tags"] as? [String] ?? []
                let notes = data["notes"] as? String ?? ""
                meta[doc.documentID] = (tags, notes)
            }
            favoriteMeta = meta

            guard !favoriteIDs.isEmpty else {
                favoriteTalents = []
                isLoading = false
                return
            }

            var profiles: [TalentProfile] = []
            for batch in stride(from: 0, to: favoriteIDs.count, by: 30) {
                let batchIDs = Array(favoriteIDs[batch..<min(batch + 30, favoriteIDs.count)])
                let snap = try await db.collection("talent_profiles")
                    .whereField(FieldPath.documentID(), in: batchIDs)
                    .getDocuments()
                for doc in snap.documents {
                    var data = doc.data()
                    data = FirebaseService.convertTimestamps(data)
                    guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                          var talent = try? JSONDecoder().decode(TalentProfile.self, from: jsonData) else { continue }
                    talent.id = doc.documentID
                    profiles.append(talent)
                }
            }
            favoriteTalents = profiles
        } catch {
            print("⚠️ [Favorites] Failed to load: \(error.localizedDescription)")
        }
        isLoading = false
        // Also load recently viewed
        await feedVM.loadRecentlyViewed()
    }
}

// MARK: - Project Card
private struct ProjectCard: View {
    let project: ProjectWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            HStack {
                Image(systemName: project.genre.icon)
                    .foregroundColor(project.genre.color)
                Text(project.title)
                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
            }
            if !project.showTitle.isEmpty {
                Text(project.showTitle)
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
            }
            HStack(spacing: TSTheme.Spacing.sm) {
                Label(project.genre.shortName, systemImage: project.genre.icon)
                    .font(.system(size: 11)).foregroundColor(project.genre.color)
                Spacer()
                Text(project.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg).stroke(TSTheme.border, lineWidth: 0.5))
    }
}

// MARK: - Add to Project Sheet
struct AddToProjectSheet: View {
    let talent: TalentProfile
    @EnvironmentObject var projectService: ProjectService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if projectService.projects.isEmpty {
                    VStack(spacing: TSTheme.Spacing.md) {
                        Image(systemName: "folder")
                            .font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                        Text("No projects yet. Create one first.")
                            .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                    }
                } else {
                    List {
                        ForEach(projectService.projects.filter { !$0.isArchived }) { project in
                            Button {
                                let member = ProjectMember(
                                    id: talent.id,
                                    talentName: talent.fullName,
                                    talentPhotoURL: talent.profilePhotoURL,
                                    stage: .saved,
                                    source: "favorites"
                                )
                                Task {
                                    await projectService.addMember(member, to: project.id)
                                    dismiss()
                                }
                            } label: {
                                HStack {
                                    Image(systemName: project.genre.icon)
                                        .foregroundColor(project.genre.color)
                                    Text(project.title)
                                        .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                    Spacer()
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Add to Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct FavoriteRow: View {
    let talent: TalentProfile
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            // Avatar
            ZStack {
                Circle()
                    .fill(talent.fameTier.color.opacity(0.2))
                    .frame(width: 52, height: 52)
                    .overlay(Circle().stroke(talent.fameTier.color.opacity(0.4), lineWidth: 1.5))

                if let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill()
                                .frame(width: 52, height: 52).clipShape(Circle())
                        } else {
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

            // Info
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(talent.fullName)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    if talent.isVerified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 12))
                            .foregroundColor(TSTheme.accent)
                    }
                }

                HStack(spacing: 6) {
                    // Fame tier
                    HStack(spacing: 3) {
                        Image(systemName: talent.fameTier.icon).font(.system(size: 9))
                        Text(talent.fameTier.rawValue).font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(talent.fameTier.color)

                    if !talent.cityOfResidence.isEmpty {
                        Text("·").foregroundColor(TSTheme.textTertiary)
                        Text(talent.cityOfResidence)
                            .font(.system(size: 12))
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }

                if !talent.headline.isEmpty {
                    Text(talent.headline)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Remove button
            Button(action: onRemove) {
                Image(systemName: "star.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.yellow)
            }
            .padding(.trailing, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// ProducerProfileView is now in ProducerProfileEditView.swift

// MARK: - Producer Settings View
struct ProducerSettingsView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var settings: AppSettings
    @StateObject private var producerStore = ProducerStore.shared
    @State private var showLanguagePicker = false
    @State private var showAccountManagement = false
    @State private var showBlockedUsers = false
    @State private var customLanguage: String = UserDefaults.standard.string(forKey: "customLanguageProducer") ?? ""

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                Form {
                    // Appearance
                    Section {
                        HStack {
                            Label("Theme", systemImage: settings.theme.icon)
                                .foregroundColor(TSTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $settings.theme) {
                                ForEach(AppTheme.allCases) { t in
                                    Text(t.displayName).tag(t)
                                }
                            }
                            .tint(TSTheme.accent)
                            .pickerStyle(.menu)
                        }

                        Button { showLanguagePicker = true } label: {
                            HStack {
                                Label(lz("language"), systemImage: "globe")
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Text("\(settings.language.flag) \(settings.language.displayName)")
                                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                    } header: { Text(lz("appearance")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // Notifications
                    Section {
                        notifToggle(
                            title: "Messages",
                            subtitle: "When a talent replies to you",
                            icon: "message.fill",
                            isOn: Binding(
                                get: { NotificationPreferences.shared.messageNotificationsEnabled },
                                set: { NotificationPreferences.shared.messageNotificationsEnabled = $0 }
                            )
                        )
                        notifToggle(
                            title: "Casting Applications",
                            subtitle: "When a talent applies to your casting call",
                            icon: "person.crop.circle.badge.plus",
                            isOn: Binding(
                                get: { NotificationPreferences.shared.applicationNotificationsEnabled },
                                set: { NotificationPreferences.shared.applicationNotificationsEnabled = $0 }
                            )
                        )
                    } header: { Text(lz("notifications")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // Privacy
                    Section {
                        HStack {
                            Label("Allow DMs From", systemImage: "message.badge.filled.fill")
                                .foregroundColor(TSTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $producerStore.privateProfile.allowDMFrom) {
                                ForEach(AllowDMFrom.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                            .tint(TSTheme.accent)
                            .pickerStyle(.menu)
                            .onChange(of: producerStore.privateProfile.allowDMFrom) { _, _ in
                                producerStore.savePrivateProfile()
                            }
                        }

                        HStack {
                            Label("Show Contact To", systemImage: "eye.fill")
                                .foregroundColor(TSTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $producerStore.privateProfile.showContactTo) {
                                ForEach(ShowContactTo.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                            .tint(TSTheme.accent)
                            .pickerStyle(.menu)
                            .onChange(of: producerStore.privateProfile.showContactTo) { _, _ in
                                producerStore.savePrivateProfile()
                            }
                        }

                        Button { showBlockedUsers = true } label: {
                            HStack {
                                Label("Blocked Users", systemImage: "hand.raised.fill")
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Text("\(producerStore.privateProfile.blockedUserIDs.count)")
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textTertiary)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                    } header: { Text("Privacy").sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)

                    // Account
                    Section {
                        Button {
                            showAccountManagement = true
                        } label: {
                            HStack {
                                Label(lz("account_management"), systemImage: "person.badge.shield.checkmark.fill")
                                    .foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12))
                                    .foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        Button(role: .destructive) { authVM.signOut() } label: {
                            HStack {
                                Label(lz("sign_out"), systemImage: "rectangle.portrait.and.arrow.right")
                                    .foregroundColor(TSTheme.danger)
                                Spacer()
                            }
                        }
                    } header: { Text(lz("account_section")).sectionHeader() }
                    .listRowBackground(TSTheme.surfacePrimary)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(lz("settings"))
            .toolbar { EmptyView() }
        }
        .sheet(isPresented: $showAccountManagement) {
            AccountManagementView().environmentObject(authVM)
        }
        .sheet(isPresented: $showLanguagePicker) {
            LanguagePickerSheet(
                selected: $settings.language,
                customLanguage: $customLanguage,
                onSelect: {
                    
                }
            )
        }
        .onAppear {
            customLanguage = UserDefaults.standard.string(forKey: "customLanguageProducer") ?? ""
        }
    }

    private func notifToggle(title: String, subtitle: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Label(title, systemImage: icon).foregroundColor(TSTheme.textPrimary)
                Text(subtitle).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            }
        }
        .tint(TSTheme.accent)
    }
}

// MARK: - Archetype Row (extracted to avoid ForEach let binding issue)
struct ArchetypeRow: View {
    let arch: Archetype
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Image(systemName: arch.icon)
                    .foregroundColor(isSelected ? arch.color : TSTheme.textTertiary)
                    .frame(width: 24)
                Text(arch.localizedName)
                    .foregroundColor(TSTheme.textPrimary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundColor(arch.color)
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
