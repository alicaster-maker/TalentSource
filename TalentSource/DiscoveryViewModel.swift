// DiscoveryViewModel.swift
// TalentSource
// Producer Discovery Dashboard — The Matrix View

import SwiftUI
import Combine
import FirebaseFirestore

// MARK: - Filter State
struct DiscoveryFilters {
    var selectedFameTiers: Set<FameTier> = []
    var selectedArchetypes: Set<Archetype> = []
    var selectedGenres: Set<RealityShowGenre> = []
    var selectedLanguages: Set<Language> = []
    var selectedGenders: Set<Gender> = []
    var selectedAvailability: Set<AvailabilityStatus> = []
    var selectedUnionStatuses: Set<UnionStatus> = []
    var willingToTravelOnly: Bool = false
    var hasRealityExpOnly: Bool = false

    var searchText: String = ""
    var minAge: Int = 0
    var maxAge: Int = 100
    var minHeight: Int = 0
    var maxHeight: Int = 250
    var verifiedOnly: Bool = false
    var hasVideoOnly: Bool = false

    var activeFilterCount: Int {
        var count = 0
        if !selectedFameTiers.isEmpty    { count += 1 }
        if !selectedArchetypes.isEmpty   { count += 1 }
        if !selectedGenres.isEmpty       { count += 1 }
        if !selectedLanguages.isEmpty    { count += 1 }
        if !selectedGenders.isEmpty      { count += 1 }
        if !selectedAvailability.isEmpty { count += 1 }
        if !selectedUnionStatuses.isEmpty{ count += 1 }
        if verifiedOnly      { count += 1 }
        if hasVideoOnly      { count += 1 }
        if willingToTravelOnly { count += 1 }
        if hasRealityExpOnly   { count += 1 }
        return count
    }

    var hasActiveFilters: Bool { activeFilterCount > 0 || !searchText.isEmpty }

    mutating func clearAll() {
        selectedFameTiers.removeAll()
        selectedArchetypes.removeAll()
        selectedGenres.removeAll()
        selectedLanguages.removeAll()
        selectedGenders.removeAll()
        selectedAvailability.removeAll()
        selectedUnionStatuses.removeAll()
        searchText = ""
        minAge = 0; maxAge = 100
        minHeight = 0; maxHeight = 250
        verifiedOnly = false
        hasVideoOnly = false
        willingToTravelOnly = false
        hasRealityExpOnly = false
    }
}

// MARK: - Sort Options
enum SortOption: String, CaseIterable, Identifiable {
    case fameTierDesc = "Fame (High → Low)"
    case fameTierAsc  = "Fame (Low → High)"
    case newest       = "Newest First"
    case nameAZ       = "Name A-Z"
    case followers    = "Most Followers"
    case rateAsc      = "Rate (Low → High)"
    case rateDesc     = "Rate (High → Low)"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .fameTierDesc, .fameTierAsc: return "crown.fill"
        case .newest:    return "clock.fill"
        case .nameAZ:    return "textformat.abc"
        case .followers: return "person.2.fill"
        case .rateAsc, .rateDesc: return "dollarsign.circle.fill"
        }
    }
}

// MARK: - Discovery ViewModel
@MainActor
final class DiscoveryViewModel: ObservableObject {
    
    // ── Data ────────────────────────────────────────
    @Published var allTalents: [TalentProfile] = []
    @Published var filteredTalents: [TalentProfile] = []
    @Published var shortlistedIDs: Set<String> = []
    
    // ── Filters & Sort ──────────────────────────────
    @Published var filters: DiscoveryFilters = DiscoveryFilters()
    @Published var sortOption: SortOption = .fameTierDesc
    
    // ── UI State ────────────────────────────────────
    @Published var isLoading: Bool = false
    @Published var selectedTalent: TalentProfile?
    @Published var showTalentDetail: Bool = false
    @Published var showFilterSheet: Bool = false
    @Published var viewMode: ViewMode = .grid
    
    enum ViewMode: String {
        case grid = "Grid"
        case list = "List"
    }
    
    private let firebase        = FirebaseService.shared
    private var lastDocument: DocumentSnapshot? = nil
    @Published var hasMore: Bool = true
    
    // ── Load Data ───────────────────────────────────
    
    func loadTalents(reset: Bool = true) async {
        guard !isLoading else { return }
        if reset { lastDocument = nil; hasMore = true }
        guard hasMore else { return }

        isLoading = true
        do {
            let (results, newCursor) = try await firebase.fetchTalentProfiles(limit: 30, after: lastDocument)
            lastDocument = newCursor
            if reset {
                allTalents = results
            } else {
                // Append and deduplicate
                let existing = Set(allTalents.map { $0.id })
                allTalents += results.filter { !existing.contains($0.id) }
            }
            hasMore = results.count == 30
            applyFilters()
        } catch {
            print("❌ [Discovery] Failed to load: \(error)")
        }
        isLoading = false
    }

    /// Load next page — call from .onAppear of last list item
    func loadMoreIfNeeded() async {
        guard hasMore, !isLoading else { return }
        await loadTalents(reset: false)
    }
    
    // ── Filtering ───────────────────────────────────
    
    func applyFilters() {
        var results = allTalents

        if !filters.searchText.isEmpty {
            let q = filters.searchText.lowercased()
            results = results.filter { t in
                t.fullName.lowercased().contains(q) ||
                t.headline.lowercased().contains(q) ||
                t.bio.lowercased().contains(q) ||
                t.personalityTags.contains { $0.lowercased().contains(q) } ||
                t.archetypes.contains { $0.rawValue.lowercased().contains(q) } ||
                t.preferredGenres.contains { $0.rawValue.lowercased().contains(q) }
            }
        }

        if !filters.selectedGenres.isEmpty {
            results = results.filter { talent in
                !talent.preferredGenres.filter { filters.selectedGenres.contains($0) }.isEmpty
            }
        }
        if !filters.selectedArchetypes.isEmpty {
            results = results.filter { talent in
                !talent.archetypes.filter { filters.selectedArchetypes.contains($0) }.isEmpty
            }
        }
        if !filters.selectedFameTiers.isEmpty {
            results = results.filter { filters.selectedFameTiers.contains($0.fameTier) }
        }
        if !filters.selectedLanguages.isEmpty {
            results = results.filter { talent in
                !talent.languages.filter { filters.selectedLanguages.contains($0.language) }.isEmpty
            }
        }
        if !filters.selectedGenders.isEmpty {
            results = results.filter { filters.selectedGenders.contains($0.gender) }
        }
        if !filters.selectedAvailability.isEmpty {
            results = results.filter { filters.selectedAvailability.contains($0.availability) }
        }
        if filters.willingToTravelOnly {
            results = results.filter { $0.willingToTravel }
        }
        if filters.hasRealityExpOnly {
            results = results.filter { $0.hasPreviousRealityExperience }
        }
        if filters.verifiedOnly {
            results = results.filter { $0.isVerified }
        }
        if filters.hasVideoOnly {
            results = results.filter { $0.selfTapeVideoURL != nil }
        }

        withAnimation(.easeInOut(duration: 0.2)) {
            filteredTalents = sortTalents(results)
        }
    }


    private func sortTalents(_ talents: [TalentProfile]) -> [TalentProfile] {
        switch sortOption {
        case .fameTierDesc:
            return talents.sorted { $0.fameTier > $1.fameTier }
        case .fameTierAsc:
            return talents.sorted { $0.fameTier < $1.fameTier }
        case .newest:
            return talents.sorted { $0.createdAt > $1.createdAt }
        case .nameAZ:
            return talents.sorted { $0.fullName < $1.fullName }
        case .followers:
            return talents.sorted { $0.socialStats.totalFollowers > $1.socialStats.totalFollowers }
        case .rateAsc:
            return talents.sorted { ($0.dayRate ?? 0) < ($1.dayRate ?? 0) }
        case .rateDesc:
            return talents.sorted { ($0.dayRate ?? 0) > ($1.dayRate ?? 0) }
        }
    }
    
    // ── Shortlist ───────────────────────────────────
    
    func toggleShortlist(for talent: TalentProfile) {
        if shortlistedIDs.contains(talent.id) {
            shortlistedIDs.remove(talent.id)
        } else {
            shortlistedIDs.insert(talent.id)
        }
    }
    
    func isShortlisted(_ talent: TalentProfile) -> Bool {
        shortlistedIDs.contains(talent.id)
    }
    
    var shortlistedTalents: [TalentProfile] {
        allTalents.filter { shortlistedIDs.contains($0.id) }
    }
    
    // ── Selection ───────────────────────────────────
    
    func selectTalent(_ talent: TalentProfile) {
        selectedTalent = talent
        showTalentDetail = true
    }
    
    // ── Clear Filters ───────────────────────────────
    
    func clearFilters() {
        filters.clearAll()
        applyFilters()
    }
}
