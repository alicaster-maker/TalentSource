// TalentDiscoveryView.swift
// TalentSource
//
// Talent-facing discovery grid — simplified version of the producer discovery feed.
// Shows other talents with limited info (non-premium producer level).

import SwiftUI
import FirebaseFirestore

struct TalentDiscoveryView: View {
    @EnvironmentObject private var followService: FollowService
    @EnvironmentObject private var messagingVM: MessagingViewModel

    @StateObject private var store = ProfileStore.shared
    private var currentTalent: TalentProfile { store.talentProfile }

    enum DiscoveryTab: String, CaseIterable {
        case talents = "Talents"
        case producers = "Producers"
    }

    @State private var selectedTab: DiscoveryTab = .talents
    @State private var talents: [TalentProfile] = []
    @State private var producers: [ProducerProfile] = []
    @State private var isLoading = true
    @State private var searchText = ""
    @State private var selectedGenre: RealityShowGenre? = nil
    @State private var selectedTalent: TalentProfile? = nil
    @State private var lastDoc: DocumentSnapshot? = nil
    @State private var hasMore = true
    @State private var producerFollowedIDs: Set<String> = []

    private let columns = [
        GridItem(.flexible(), spacing: TSTheme.Spacing.md),
        GridItem(.flexible(), spacing: TSTheme.Spacing.md)
    ]

    // MARK: - Filtered talents

    private var filteredTalents: [TalentProfile] {
        var result = talents

        // Exclude own profile
        if let uid = FirebaseService.shared.currentUserID {
            result = result.filter { $0.id != uid }
        }

        // Genre filter
        if let genre = selectedGenre {
            result = result.filter { $0.preferredGenres.contains(genre) }
        }

        // Search filter
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter {
                $0.fullName.lowercased().contains(query) ||
                $0.headline.lowercased().contains(query) ||
                $0.archetypes.contains(where: { $0.rawValue.lowercased().contains(query) }) ||
                $0.preferredGenres.contains(where: { $0.rawValue.lowercased().contains(query) })
            }
        }

        return result
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Segmented control
                    Picker("", selection: $selectedTab) {
                        ForEach(DiscoveryTab.allCases, id: \.self) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.vertical, TSTheme.Spacing.sm)

                    if selectedTab == .talents {
                        if isLoading && talents.isEmpty {
                            Spacer()
                            ProgressView().tint(TSTheme.accent)
                            Spacer()
                        } else if filteredTalents.isEmpty {
                            emptyState
                        } else {
                            talentGrid
                        }
                    } else {
                        producerList
                    }
                }
            }
            .navigationTitle(lz("discover"))
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: selectedTab == .talents ? lz("search_talents") : "Search producers")
            .sheet(item: $selectedTalent) { talent in
                TalentPublicProfileView(talent: talent, currentTalent: currentTalent)
                    .environmentObject(followService)
                    .environmentObject(messagingVM)
            }
            .task {
                await loadTalents()
                await loadProducers()
            }
        }
    }

    // MARK: - Grid

    private var talentGrid: some View {
        ScrollView {
            VStack(spacing: TSTheme.Spacing.md) {
                genreFilter

                LazyVGrid(columns: columns, spacing: TSTheme.Spacing.md) {
                    ForEach(filteredTalents) { talent in
                        Button { selectedTalent = talent } label: {
                            TalentCardView(talent: talent, showPhoto: false)
                        }
                        .buttonStyle(ScalePressStyle())
                        .onAppear {
                            if talent.id == filteredTalents.last?.id && hasMore {
                                Task { await loadMore() }
                            }
                        }
                    }
                }
                .padding(.horizontal, TSTheme.Spacing.md)

                if isLoading {
                    ProgressView()
                        .tint(TSTheme.accent)
                        .padding()
                }

                Spacer().frame(height: 80)
            }
        }
    }

    // MARK: - Genre Filter

    private var genreFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: TSTheme.Spacing.sm) {
                // "All" chip
                genreChip(label: lz("all"), icon: "sparkles", color: TSTheme.accent, isSelected: selectedGenre == nil) {
                    selectedGenre = nil
                }

                ForEach(RealityShowGenre.allCases) { genre in
                    genreChip(
                        label: genre.shortName,
                        icon: genre.icon,
                        color: genre.color,
                        isSelected: selectedGenre == genre
                    ) {
                        selectedGenre = selectedGenre == genre ? nil : genre
                    }
                }
            }
            .padding(.horizontal, TSTheme.Spacing.md)
            .padding(.vertical, TSTheme.Spacing.sm)
        }
    }

    @ViewBuilder
    private func genreChip(label: String, icon: String, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(isSelected ? .white : color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? color : color.opacity(0.12))
            .cornerRadius(TSTheme.Radius.full)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: TSTheme.Spacing.lg) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 52))
                .foregroundColor(TSTheme.textTertiary)
            Text(lz("no_talents"))
                .font(TSTheme.Font.title2)
                .foregroundColor(TSTheme.textPrimary)
        }
    }

    // MARK: - Data Loading

    private func loadTalents() async {
        guard talents.isEmpty else { return }
        isLoading = true
        do {
            let result = try await FirebaseService.shared.fetchTalentProfiles(limit: 30)
            talents = result.profiles
            lastDoc = result.lastDoc
            hasMore = result.lastDoc != nil
        } catch {
            print("[TalentDiscovery] Failed to load: \(error.localizedDescription)")
        }
        isLoading = false
    }

    private func loadMore() async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        do {
            let result = try await FirebaseService.shared.fetchTalentProfiles(limit: 30, after: lastDoc)
            talents.append(contentsOf: result.profiles)
            lastDoc = result.lastDoc
            hasMore = result.lastDoc != nil
        } catch {
            print("[TalentDiscovery] Failed to load more: \(error.localizedDescription)")
        }
        isLoading = false
    }

    // MARK: - Producer Discovery

    private var producerList: some View {
        let filtered = searchText.isEmpty ? producers : producers.filter {
            $0.fullName.localizedCaseInsensitiveContains(searchText) ||
            $0.company.localizedCaseInsensitiveContains(searchText)
        }

        return Group {
            if producers.isEmpty {
                VStack(spacing: TSTheme.Spacing.lg) {
                    Spacer()
                    Image(systemName: "video.fill")
                        .font(.system(size: 52))
                        .foregroundColor(TSTheme.textTertiary)
                    Text("No producers found")
                        .font(TSTheme.Font.title2)
                        .foregroundColor(TSTheme.textPrimary)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: TSTheme.Spacing.sm) {
                        ForEach(filtered) { producer in
                            producerRow(producer)
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.md)
                    .padding(.top, TSTheme.Spacing.sm)
                }
            }
        }
    }

    private func producerRow(_ producer: ProducerProfile) -> some View {
        let isFollowed = producerFollowedIDs.contains(producer.id)
        return HStack(spacing: TSTheme.Spacing.md) {
            Circle()
                .fill(TSTheme.accent.opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay(
                    Text(String(producer.fullName.prefix(1)))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(TSTheme.accent)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(producer.displayName)
                    .font(TSTheme.Font.body)
                    .fontWeight(.medium)
                    .foregroundColor(TSTheme.textPrimary)
                if !producer.company.isEmpty {
                    Text(producer.company)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                }
                if !producer.genreSpecialties.isEmpty {
                    Text(producer.genreSpecialties.prefix(2).map(\.shortName).joined(separator: ", "))
                        .font(TSTheme.Font.micro)
                        .foregroundColor(TSTheme.textTertiary)
                }
            }

            Spacer()

            Button {
                guard let uid = FirebaseService.shared.currentUserID else { return }
                if isFollowed {
                    producerFollowedIDs.remove(producer.id)
                    FollowService.shared.unfollowAsProducer(producerUID: uid, talentUID: producer.id)
                } else {
                    producerFollowedIDs.insert(producer.id)
                    FollowService.shared.followAsProducer(producerUID: uid, talentUID: producer.id)
                }
            } label: {
                Text(isFollowed ? "Following" : "Follow")
                    .font(TSTheme.Font.caption)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(isFollowed ? TSTheme.surfacePrimary : TSTheme.accent)
                    .foregroundColor(isFollowed ? TSTheme.textPrimary : .white)
                    .cornerRadius(TSTheme.Radius.full)
                    .overlay(
                        RoundedRectangle(cornerRadius: TSTheme.Radius.full)
                            .stroke(isFollowed ? TSTheme.border : Color.clear, lineWidth: 1)
                    )
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private func loadProducers() async {
        let db = Firestore.firestore()
        do {
            let snapshot = try await db.collection("producers")
                .limit(to: 30)
                .getDocuments()

            producers = snapshot.documents.compactMap { doc -> ProducerProfile? in
                var data = doc.data()
                data = ProfileStore.convertTimestamps(data)
                guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                      var profile = try? JSONDecoder().decode(ProducerProfile.self, from: jsonData) else { return nil }
                profile.id = doc.documentID
                return profile
            }
        } catch {
            print("[TalentDiscovery] Failed to load producers: \(error.localizedDescription)")
        }
    }
}
