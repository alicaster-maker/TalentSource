// DiscoveryFeedViewModel.swift
// TalentSource — Smart ranking + feed management for the swipe discovery feed
// Separate from DiscoveryViewModel to keep the old grid-based discovery intact.

import SwiftUI
import Combine
import FirebaseFirestore

// ──────────────────────────────────────────────────────────────────────────────
// MARK: - Feed Item (wrapper around TalentProfile with feed metadata)
// ──────────────────────────────────────────────────────────────────────────────

struct FeedItem: Identifiable {
    let id: String            // same as talent.id
    let talent: TalentProfile
    let isBoosted: Bool
    let aiMatchPercent: Int?  // nil until backend returns AI match score
    let rankScore: Double     // computed ranking score

    init(talent: TalentProfile, isBoosted: Bool = false, aiMatchPercent: Int? = nil, rankScore: Double = 0) {
        self.id             = talent.id
        self.talent         = talent
        self.isBoosted      = isBoosted
        self.aiMatchPercent = aiMatchPercent
        self.rankScore      = rankScore
    }
}

// ──────────────────────────────────────────────────────────────────────────────
// MARK: - Feed State
// ──────────────────────────────────────────────────────────────────────────────

enum FeedState: Equatable {
    case loading
    case loaded
    case empty
    case error(String)

    static func == (lhs: FeedState, rhs: FeedState) -> Bool {
        switch (lhs, rhs) {
        case (.loading, .loading), (.loaded, .loaded), (.empty, .empty): return true
        case (.error(let a), .error(let b)): return a == b
        default: return false
        }
    }
}

// ──────────────────────────────────────────────────────────────────────────────
// MARK: - DiscoveryFeedViewModel
// ──────────────────────────────────────────────────────────────────────────────

@MainActor
final class DiscoveryFeedViewModel: ObservableObject {

    // ── Feed State ────────────────────────────────────────────────────────────
    @Published var feed: [FeedItem]   = []
    @Published var feedState: FeedState = .loading
    @Published var currentIndex: Int  = 0

    // ── Shortlist ─────────────────────────────────────────────────────────────
    @Published var shortlistedTalents: Set<String> = []  // talent IDs

    // ── Filters (applied in loadFeed/applyFilters) ────────────────────────────
    @Published var filterGenders: Set<Gender>             = []
    @Published var filterGenres: Set<RealityShowGenre>    = []
    @Published var filterAvailability: Set<AvailabilityStatus> = []
    @Published var filterVerifiedOnly: Bool    = false
    @Published var filterHasVideoOnly: Bool    = false
    @Published var filterWillingToTravel: Bool = false

    // ── Seen / Recent window ──────────────────────────────────────────────────
    /// Talent IDs seen in the current session — avoids repeating
    private var recentlySeenIDs: [String] = []
    private let recentWindowSize = 20

    // ── Pagination cursor ─────────────────────────────────────────────────────
    private var cursor: Int = 0           // page offset into ranked list
    private let pageSize: Int = 10
    private var isLoadingMore = false
    private var allRanked: [FeedItem] = []  // full ranked list from "backend"

    // ── Computed ──────────────────────────────────────────────────────────────
    var activeFilterCount: Int {
        var c = 0
        if !filterGenders.isEmpty      { c += 1 }
        if !filterGenres.isEmpty       { c += 1 }
        if !filterAvailability.isEmpty { c += 1 }
        if filterVerifiedOnly          { c += 1 }
        if filterHasVideoOnly          { c += 1 }
        if filterWillingToTravel       { c += 1 }
        return c
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MARK: - Feed Loading
    // ──────────────────────────────────────────────────────────────────────────

    /// Initial load. Call on .onAppear.
    func loadFeed() {
        guard feed.isEmpty else { return }
        feedState = .loading
        Task {
            // Fetch real talent data from Firestore
            if let (profiles, _) = try? await FirebaseService.shared.fetchTalentProfiles(limit: 50) {
                loadedTalents = profiles
            }
            allRanked = buildRankedList()
            let page = nextPage()
            feed = page
            feedState = page.isEmpty ? .empty : .loaded
            cursor = page.count
        }
    }

    /// Reload from scratch (end-of-feed / pull-to-refresh)
    func reload() {
        feed = []
        cursor = 0
        recentlySeenIDs = []
        currentIndex = 0
        allRanked = []
        feedState = .loading
        Task {
            if let (profiles, _) = try? await FirebaseService.shared.fetchTalentProfiles(limit: 50) {
                loadedTalents = profiles
            }
            allRanked = buildRankedList()
            let page = nextPage()
            feed = page
            feedState = page.isEmpty ? .empty : .loaded
            cursor = page.count
        }
    }

    /// Append next page (triggered when user is 2-3 cards from end)
    func loadMore() {
        guard !isLoadingMore, cursor < allRanked.count else { return }
        isLoadingMore = true
        Task {
            // Simulated network latency — replace with real paginated API call
            try? await Task.sleep(nanoseconds: 300_000_000)
            let page = nextPage()
            feed.append(contentsOf: page)
            cursor += page.count
            isLoadingMore = false
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MARK: - Ranking Engine
    // ──────────────────────────────────────────────────────────────────────────

    /// Builds the full ranked feed list from data source.
    /// PLUG IN: replace TalentProfile.mockTalents with your API fetch result.
    /// Live talent data loaded by loadFeed(). Replace TalentProfile.mockTalents
    /// assignment with Firestore fetch when real data is ready.
    private var loadedTalents: [TalentProfile] = []

    /// Public read-only access to the loaded talent pool.
    /// Views use this for search and top-visited strip.
    var allTalents: [TalentProfile] {
        #if DEBUG
        return loadedTalents.isEmpty ? TalentProfile.mockTalents : loadedTalents
        #else
        return loadedTalents
        #endif
    }

    private func buildRankedList() -> [FeedItem] {
        let allTalents = self.allTalents

        // Apply filters
        let filtered = allTalents.filter { passes(talent: $0) }

        // Score each talent
        let scored = filtered.map { talent -> FeedItem in
            let score = rankScore(for: talent)
            let aiMatch = simulateAIMatch(for: talent)
            // Boosted = high fame tier or explicitly flagged (backend will set this)
            let isBoosted = talent.fameTier >= .established
            return FeedItem(
                talent: talent,
                isBoosted: isBoosted,
                aiMatchPercent: aiMatch,
                rankScore: score
            )
        }

        // Sort: boosted first within their 30% interleave, then by score
        return interleave(scored: scored)
    }

    /// Scoring function — plug in ML model scores from backend when available.
    private func rankScore(for talent: TalentProfile) -> Double {
        var score = 0.0

        // Fame tier weight (0–5 normalized to 0–50 pts)
        score += Double(talent.fameTier.rank) * 10.0

        // Verified boost
        if talent.isVerified { score += 15 }

        // Follower reach (log scale)
        let totalFollowers = talent.socialStats.totalFollowers
        if totalFollowers > 0 {
            score += log10(Double(totalFollowers)) * 5
        }

        // Profile completeness (0–100)
        score += Double(Int(talent.profileCompletionPercentage)) * 0.3

        // Availability bonus
        if talent.availability == .available { score += 10 }

        // Has reality TV experience
        if talent.hasPreviousRealityExperience { score += 8 }

        // Profile views (popularity signal — log scale)
        if talent.profileViews > 0 {
            score += log10(Double(talent.profileViews)) * 3
        }

        // Recency penalty — recently seen profiles score lower
        if recentlySeenIDs.contains(talent.id) {
            score -= 50
        }

        return score
    }

    /// AI match simulation (replace with backend model when available).
    private func simulateAIMatch(for talent: TalentProfile) -> Int? {
        // Only show AI match for verified talents with solid profiles
        guard talent.isVerified, Int(talent.profileCompletionPercentage) > 50 else { return nil }
        let base = 55
        let bonus = (talent.fameTier.rank * 7) + (talent.isVerified ? 10 : 0)
        let noise = Int.random(in: 0...8)
        return min(base + bonus + noise, 99)
    }

    /// Interleave boosted and organic results (every 3rd card is a boosted one)
    private func interleave(scored: [FeedItem]) -> [FeedItem] {
        let boosted  = scored.filter {  $0.isBoosted }.sorted { $0.rankScore > $1.rankScore }
        let organic  = scored.filter { !$0.isBoosted }.sorted { $0.rankScore > $1.rankScore }

        var result: [FeedItem] = []
        var bi = 0, oi = 0

        while oi < organic.count {
            // Every 3rd slot: insert a boosted card if available
            if result.count % 3 == 2, bi < boosted.count {
                result.append(boosted[bi])
                bi += 1
            } else {
                result.append(organic[oi])
                oi += 1
            }
        }
        // Append remaining boosted at end
        while bi < boosted.count {
            result.append(boosted[bi])
            bi += 1
        }
        return result
    }

    /// Returns next page from allRanked, skipping recently seen
    private func nextPage() -> [FeedItem] {
        let slice = allRanked.dropFirst(cursor).prefix(pageSize)
        return Array(slice)
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MARK: - Filtering
    // ──────────────────────────────────────────────────────────────────────────

    private func passes(talent: TalentProfile) -> Bool {
        if !filterGenders.isEmpty, !filterGenders.contains(talent.gender) { return false }
        if !filterGenres.isEmpty,
           !filterGenres.intersects(Set(talent.preferredGenres)) { return false }
        if !filterAvailability.isEmpty,
           !filterAvailability.contains(talent.availability) { return false }
        if filterVerifiedOnly, !talent.isVerified { return false }
        if filterHasVideoOnly, talent.selfTapeVideoURL == nil { return false }
        if filterWillingToTravel, !talent.willingToTravel { return false }
        return true
    }

    func toggleGender(_ g: Gender) {
        if filterGenders.contains(g) { filterGenders.remove(g) }
        else { filterGenders.insert(g) }
    }
    func toggleGenre(_ g: RealityShowGenre) {
        if filterGenres.contains(g) { filterGenres.remove(g) }
        else { filterGenres.insert(g) }
    }
    func toggleAvailability(_ a: AvailabilityStatus) {
        if filterAvailability.contains(a) { filterAvailability.remove(a) }
        else { filterAvailability.insert(a) }
    }

    func clearFilters() {
        filterGenders = []
        filterGenres = []
        filterAvailability = []
        filterVerifiedOnly = false
        filterHasVideoOnly = false
        filterWillingToTravel = false
    }

    func applyFilters() {
        reload()
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MARK: - Shortlist
    // ──────────────────────────────────────────────────────────────────────────

    func toggleShortlist(_ talent: TalentProfile) {
        if shortlistedTalents.contains(talent.id) {
            shortlistedTalents.remove(talent.id)
        } else {
            shortlistedTalents.insert(talent.id)
        }
        saveShortlist()
        // Firestore sync
        Task { await syncFavoriteToFirestore(talentId: talent.id, isFavorite: shortlistedTalents.contains(talent.id)) }
    }

    func isShortlisted(_ talent: TalentProfile) -> Bool {
        shortlistedTalents.contains(talent.id)
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MARK: - View Tracking
    // ──────────────────────────────────────────────────────────────────────────

    func markViewed(_ talent: TalentProfile) {
        // Recent-seen rolling window
        recentlySeenIDs.removeAll { $0 == talent.id }
        recentlySeenIDs.append(talent.id)
        if recentlySeenIDs.count > recentWindowSize {
            recentlySeenIDs.removeFirst()
        }
        // TODO: POST /analytics/view { talent_id, viewer_id, timestamp }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MARK: - Persistence (UserDefaults cache + Firestore authority)
    // ──────────────────────────────────────────────────────────────────────────

    private let kShortlist = "ts_feed_shortlist"
    private var favoritesListener: ListenerRegistration?

    private var signOutObserver: Any?

    init() {
        loadShortlist()
        signOutObserver = NotificationCenter.default.addObserver(
            forName: .tsSignOut, object: nil, queue: .main
        ) { [weak self] _ in
            self?.stopFavoritesListener()
            self?.shortlistedTalents = []
            self?.feed = []
            self?.loadedTalents = []
        }
    }

    deinit {
        favoritesListener?.remove()
        if let obs = signOutObserver { NotificationCenter.default.removeObserver(obs) }
    }

    private func loadShortlist() {
        if let saved = UserDefaults.standard.array(forKey: kShortlist) as? [String] {
            shortlistedTalents = Set(saved)
        }
    }

    private func saveShortlist() {
        UserDefaults.standard.set(Array(shortlistedTalents), forKey: kShortlist)
    }

    // MARK: - Firestore Favorites

    func startFavoritesListener() {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        favoritesListener?.remove()
        let db = Firestore.firestore()
        favoritesListener = db.collection("users").document(uid)
            .collection("favorites")
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else { return }
                Task { @MainActor in
                    self.shortlistedTalents = Set(docs.map(\.documentID))
                    self.saveShortlist()
                }
            }
    }

    func stopFavoritesListener() {
        favoritesListener?.remove()
        favoritesListener = nil
    }

    private func syncFavoriteToFirestore(talentId: String, isFavorite: Bool) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        let ref = db.collection("users").document(uid).collection("favorites").document(talentId)
        do {
            if isFavorite {
                try await ref.setData([
                    "addedAt": FieldValue.serverTimestamp(),
                    "tags": [] as [String],
                    "notes": ""
                ], merge: true)

                // Increment savesCount on talent profile
                try await db.collection("talent_profiles").document(talentId).updateData([
                    "savesCount": FieldValue.increment(Int64(1))
                ])

                // Track daily save analytics
                AnalyticsService.shared.trackSave(talentID: talentId)

                // Send profile saved notification
                let producerName = await FirebaseService.shared.fetchProducerProfile()?.fullName ?? "A producer"
                NotificationService.shared.sendProfileSavedNotification(by: producerName)

                // Write activity feed item
                FollowService.writeActivityItem(
                    recipientUID: talentId,
                    type: "profile_saved",
                    actorName: producerName,
                    actorUID: uid,
                    message: "\(producerName) saved your profile"
                )
            } else {
                try await ref.delete()
                // Track daily unsave analytics
                AnalyticsService.shared.trackUnsave(talentID: talentId)
                // Decrement savesCount
                try? await db.collection("talent_profiles").document(talentId).updateData([
                    "savesCount": FieldValue.increment(Int64(-1))
                ])
            }
        } catch {
            print("⚠️ [Favorites] Firestore sync failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Favorite Metadata (tags + notes)

    func updateFavoriteMeta(talentId: String, tags: [String], notes: String) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        let ref = db.collection("users").document(uid).collection("favorites").document(talentId)
        do {
            try await ref.updateData([
                "tags": tags,
                "notes": notes
            ])
        } catch {
            print("⚠️ [Favorites] Update meta failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Recently Viewed

    @Published var recentlyViewedTalents: [TalentProfile] = []

    func recordProducerView(talent: TalentProfile) {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        let ref = db.collection("users").document(uid).collection("recentViews").document(talent.id)
        Task {
            try? await ref.setData([
                "viewedAt": FieldValue.serverTimestamp(),
                "talentName": talent.fullName,
                "talentPhotoURL": talent.profilePhotoURL ?? NSNull()
            ])
        }
        // Update local list (keep last 20)
        recentlyViewedTalents.removeAll { $0.id == talent.id }
        recentlyViewedTalents.insert(talent, at: 0)
        if recentlyViewedTalents.count > 20 {
            recentlyViewedTalents = Array(recentlyViewedTalents.prefix(20))
        }
    }

    func loadRecentlyViewed() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            let snapshot = try await db.collection("users").document(uid)
                .collection("recentViews")
                .order(by: "viewedAt", descending: true)
                .limit(to: 20)
                .getDocuments()

            var profiles: [TalentProfile] = []
            for doc in snapshot.documents {
                if let profile = await FirebaseService.shared.fetchTalentProfile(uid: doc.documentID) {
                    profiles.append(profile)
                }
            }
            recentlyViewedTalents = profiles
        } catch {
            print("⚠️ [RecentViews] Load failed: \(error.localizedDescription)")
        }
    }
}

// ──────────────────────────────────────────────────────────────────────────────
// MARK: - Set extension for convenience
// ──────────────────────────────────────────────────────────────────────────────

private extension Set {
    func intersects(_ other: Set<Element>) -> Bool {
        !self.isDisjoint(with: other)
    }
}
