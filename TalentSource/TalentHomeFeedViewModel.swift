// TalentHomeFeedViewModel.swift
// TalentSource — Home feed for talent users

import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class TalentHomeFeedViewModel: ObservableObject {

    // MARK: - Published State
    @Published var castingPicks: [CastingCall] = []
    @Published var trendingProducers: [ProducerProfile] = []
    @Published var peopleYouMayKnow: [TalentProfile] = []
    @Published var isLoading = true

    private var followedProducerUIDs: [String] = []

    // MARK: - Load All Sections

    func loadFeed() async {
        isLoading = true
        async let picks = fetchCastingPicks()
        async let producers = fetchTrendingProducers()
        async let people = fetchPeopleYouMayKnow()
        castingPicks = await picks
        trendingProducers = await producers
        peopleYouMayKnow = await people
        isLoading = false
    }

    // MARK: - Casting Picks

    /// Casting calls from producers the talent follows, deadline in future
    private func fetchCastingPicks() async -> [CastingCall] {
        guard let uid = FirebaseService.shared.currentUserID else { return [] }
        let db = Firestore.firestore()

        // Get followed producer UIDs
        do {
            let followingDocs = try await db.collection("users").document(uid)
                .collection("following").getDocuments()
            followedProducerUIDs = followingDocs.documents.map(\.documentID)
        } catch {
            print("⚠️ [HomeFeed] Failed to load following: \(error.localizedDescription)")
        }

        guard !followedProducerUIDs.isEmpty else { return [] }

        // Firestore 'in' queries limited to 30 values
        let batch = Array(followedProducerUIDs.prefix(30))
        do {
            let snapshot = try await db.collection("castingCalls")
                .whereField("producerID", in: batch)
                .order(by: "deadline", descending: false)
                .limit(to: 10)
                .getDocuments()

            return snapshot.documents.compactMap { doc -> CastingCall? in
                var data = doc.data()
                data = ProfileStore.convertTimestamps(data)
                guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                      var call = try? JSONDecoder().decode(CastingCall.self, from: jsonData) else { return nil }
                call.id = doc.documentID
                // Only include non-expired
                return call.isExpired ? nil : call
            }
        } catch {
            print("⚠️ [HomeFeed] Failed to fetch casting picks: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Trending Producers

    private func fetchTrendingProducers() async -> [ProducerProfile] {
        let db = Firestore.firestore()
        do {
            let snapshot = try await db.collection("producers")
                .limit(to: 10)
                .getDocuments()

            return snapshot.documents.compactMap { doc -> ProducerProfile? in
                var data = doc.data()
                data = ProfileStore.convertTimestamps(data)
                guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                      var profile = try? JSONDecoder().decode(ProducerProfile.self, from: jsonData) else { return nil }
                profile.id = doc.documentID
                return profile
            }
        } catch {
            print("⚠️ [HomeFeed] Failed to fetch trending producers: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - People You May Know

    private func fetchPeopleYouMayKnow() async -> [TalentProfile] {
        guard let uid = FirebaseService.shared.currentUserID else { return [] }
        let db = Firestore.firestore()
        let currentProfile = ProfileStore.shared.talentProfile
        let followingIDs = FollowService.shared.following

        do {
            let snapshot = try await db.collection("talent_profiles")
                .limit(to: 20)
                .getDocuments()

            let allTalents: [TalentProfile] = snapshot.documents.compactMap { doc in
                var data = doc.data()
                data = ProfileStore.convertTimestamps(data)
                guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                      var profile = try? JSONDecoder().decode(TalentProfile.self, from: jsonData) else { return nil }
                profile.id = doc.documentID
                return profile
            }

            // Filter out self and already-followed
            let candidates = allTalents.filter { $0.id != uid && !followingIDs.contains($0.id) }

            // Score by shared genres
            let myGenres = Set(currentProfile.preferredGenres)
            let scored = candidates.map { talent -> (TalentProfile, Int) in
                let shared = Set(talent.preferredGenres).intersection(myGenres).count
                return (talent, shared)
            }
            .sorted { $0.1 > $1.1 }

            return Array(scored.prefix(6).map(\.0))
        } catch {
            print("⚠️ [HomeFeed] Failed to fetch people you may know: \(error.localizedDescription)")
            return []
        }
    }
}
