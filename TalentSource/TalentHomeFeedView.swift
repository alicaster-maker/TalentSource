// TalentHomeFeedView.swift
// TalentSource — Home feed for talent users with social content

import SwiftUI

struct TalentHomeFeedView: View {
    @StateObject private var vm = TalentHomeFeedViewModel()
    @StateObject private var store = ProfileStore.shared
    @EnvironmentObject private var followService: FollowService
    @EnvironmentObject private var messagingVM: MessagingViewModel

    @State private var showFollowersList = false
    @State private var showFollowingList = false
    @State private var showNotifications = false
    @State private var selectedTalent: TalentProfile? = nil
    @StateObject private var notifVM = NotificationCenterViewModel()

    private var currentTalent: TalentProfile { store.talentProfile }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                if vm.isLoading {
                    ProgressView().tint(TSTheme.accent)
                } else {
                    ScrollView {
                        VStack(spacing: TSTheme.Spacing.xl) {
                            greetingHeader
                            pendingRequestsSection
                            statsCards
                            TalentAnalyticsSection()
                            castingPicksSection
                            trendingProducersSection
                            peopleYouMayKnowSection
                            Spacer().frame(height: 60)
                        }
                        .padding(.horizontal, TSTheme.Spacing.lg)
                    }
                }
            }
            .navigationTitle(lz("dashboard"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNotifications = true } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "bell.fill")
                                .foregroundColor(TSTheme.textSecondary)
                            if notifVM.unreadCount > 0 {
                                Text("\(notifVM.unreadCount)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(3)
                                    .background(TSTheme.danger)
                                    .clipShape(Circle())
                                    .offset(x: 6, y: -6)
                            }
                        }
                    }
                }
            }
            .task {
                await vm.loadFeed()
                notifVM.startListener()
                if let uid = FirebaseService.shared.currentUserID {
                    await AnalyticsService.shared.fetchMetrics(for: uid)
                }
            }
            .onDisappear { notifVM.stopListener() }
            .sheet(isPresented: $showNotifications) {
                NotificationCenterView()
            }
            .sheet(item: $selectedTalent) { talent in
                TalentPublicProfileView(talent: talent, currentTalent: currentTalent)
                    .environmentObject(followService)
                    .environmentObject(messagingVM)
            }
        }
    }

    // MARK: - Greeting Header

    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.xs) {
            Text(greetingText)
                .font(TSTheme.Font.headline)
                .foregroundColor(TSTheme.textPrimary)
            Text(currentTalent.headline.isEmpty ? "Welcome back!" : currentTalent.headline)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, TSTheme.Spacing.sm)
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = currentTalent.firstName.isEmpty ? "there" : currentTalent.firstName
        switch hour {
        case 5..<12: return "Good morning, \(name)"
        case 12..<17: return "Good afternoon, \(name)"
        default: return "Good evening, \(name)"
        }
    }

    // MARK: - Pending Requests

    @ViewBuilder
    private var pendingRequestsSection: some View {
        if !followService.pendingRequests.isEmpty {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                Label("Follow Requests (\(followService.pendingRequests.count))", systemImage: "person.badge.clock.fill")
                    .font(TSTheme.Font.callout)
                    .fontWeight(.semibold)
                    .foregroundColor(TSTheme.textPrimary)

                ForEach(followService.pendingRequests) { request in
                    HStack {
                        Circle()
                            .fill(TSTheme.accent.opacity(0.2))
                            .frame(width: 36, height: 36)
                            .overlay(
                                Text(request.fromInitials)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(TSTheme.accent)
                            )
                        Text(request.fromName)
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textPrimary)
                        Spacer()
                        Button {
                            followService.acceptRequest(request)
                        } label: {
                            Text("Accept")
                                .font(TSTheme.Font.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(TSTheme.accent)
                                .foregroundColor(.white)
                                .cornerRadius(TSTheme.Radius.sm)
                        }
                        Button {
                            followService.declineRequest(request)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 12))
                                .foregroundColor(TSTheme.textTertiary)
                        }
                    }
                    .padding(TSTheme.Spacing.sm)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                }
            }
        }
    }

    // MARK: - Stats Cards

    private var statsCards: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: TSTheme.Spacing.sm),
            GridItem(.flexible(), spacing: TSTheme.Spacing.sm)
        ], spacing: TSTheme.Spacing.sm) {
            statCard(
                icon: "person.2.fill",
                value: "\(currentTalent.followersCount)",
                label: "Followers"
            ) { showFollowersList = true }
            statCard(
                icon: "person.badge.plus",
                value: "\(currentTalent.followingCount)",
                label: "Following"
            ) { showFollowingList = true }
            statCard(
                icon: "eye.fill",
                value: "\(currentTalent.profileViews)",
                label: "Profile Views"
            ) { }
            statCard(
                icon: "star.fill",
                value: "\(currentTalent.savesCount)",
                label: "Saves"
            ) { }
        }
    }

    private func statCard(icon: String, value: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: TSTheme.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(TSTheme.accent)
                Text(value)
                    .font(TSTheme.Font.title2)
                    .fontWeight(.bold)
                    .foregroundColor(TSTheme.textPrimary)
                Text(label)
                    .font(TSTheme.Font.micro)
                    .foregroundColor(TSTheme.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(TSTheme.Spacing.md)
            .background(TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Casting Picks

    @ViewBuilder
    private var castingPicksSection: some View {
        if !vm.castingPicks.isEmpty {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                sectionHeader("Casting Picks", icon: "megaphone.fill")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.md) {
                        ForEach(vm.castingPicks) { call in
                            castingPickCard(call)
                        }
                    }
                }
            }
        }
    }

    private func castingPickCard(_ call: CastingCall) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.xs) {
            Text(call.title)
                .font(TSTheme.Font.callout)
                .fontWeight(.semibold)
                .foregroundColor(TSTheme.textPrimary)
                .lineLimit(2)
            Text(call.producerCompany)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.accent)
            HStack(spacing: 4) {
                Image(systemName: call.realityGenre.icon)
                    .font(.system(size: 10))
                Text(call.realityGenre.shortName)
                    .font(TSTheme.Font.micro)
            }
            .foregroundColor(TSTheme.textTertiary)
        }
        .padding(TSTheme.Spacing.md)
        .frame(width: 200, alignment: .leading)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    // MARK: - Trending Producers

    @ViewBuilder
    private var trendingProducersSection: some View {
        if !vm.trendingProducers.isEmpty {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                sectionHeader("Trending Producers", icon: "video.fill")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.md) {
                        ForEach(vm.trendingProducers) { producer in
                            producerCard(producer)
                        }
                    }
                }
            }
        }
    }

    private func producerCard(_ producer: ProducerProfile) -> some View {
        VStack(spacing: TSTheme.Spacing.xs) {
            Circle()
                .fill(TSTheme.accent.opacity(0.15))
                .frame(width: 50, height: 50)
                .overlay(
                    Text(String(producer.fullName.prefix(1)))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(TSTheme.accent)
                )
            Text(producer.displayName)
                .font(TSTheme.Font.caption)
                .fontWeight(.medium)
                .foregroundColor(TSTheme.textPrimary)
                .lineLimit(1)
            if !producer.genreSpecialties.isEmpty {
                Text(producer.genreSpecialties.first?.shortName ?? "")
                    .font(TSTheme.Font.micro)
                    .foregroundColor(TSTheme.textTertiary)
            }
        }
        .frame(width: 90)
        .padding(TSTheme.Spacing.sm)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    // MARK: - People You May Know

    @ViewBuilder
    private var peopleYouMayKnowSection: some View {
        if !vm.peopleYouMayKnow.isEmpty {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                sectionHeader("People You May Know", icon: "person.3.fill")

                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: TSTheme.Spacing.sm),
                    GridItem(.flexible(), spacing: TSTheme.Spacing.sm)
                ], spacing: TSTheme.Spacing.sm) {
                    ForEach(vm.peopleYouMayKnow) { talent in
                        Button { selectedTalent = talent } label: {
                            suggestedTalentCard(talent)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func suggestedTalentCard(_ talent: TalentProfile) -> some View {
        VStack(spacing: TSTheme.Spacing.xs) {
            Circle()
                .fill(talent.fameTier.color.opacity(0.2))
                .frame(width: 44, height: 44)
                .overlay(
                    Text(talent.avatarInitials)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(talent.fameTier.color)
                )
            Text(talent.fullName)
                .font(TSTheme.Font.caption)
                .fontWeight(.medium)
                .foregroundColor(TSTheme.textPrimary)
                .lineLimit(1)
            if let archetype = talent.primaryArchetype {
                Text(archetype.rawValue)
                    .font(TSTheme.Font.micro)
                    .foregroundColor(TSTheme.textTertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(TSTheme.Font.callout)
            .fontWeight(.semibold)
            .foregroundColor(TSTheme.textPrimary)
    }
}
