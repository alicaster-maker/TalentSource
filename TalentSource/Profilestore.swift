// ProfileStore.swift
// TalentSource — Single source of truth for current talent profile
// Both OnboardingViewModel and MyProfileView read/write here

import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()

    @Published var talentProfile: TalentProfile = {
        // Load from UserDefaults if saved, else empty profile
        if let data = UserDefaults.standard.data(forKey: "ts_talent_profile"),
           let saved = try? JSONDecoder().decode(TalentProfile.self, from: data) {
            return saved
        }
        return TalentProfile()
    }()

    @Published var privateProfile: TalentProfilePrivate = {
        if let data = UserDefaults.standard.data(forKey: "ts_talent_private"),
           let saved = try? JSONDecoder().decode(TalentProfilePrivate.self, from: data) {
            return saved
        }
        return TalentProfilePrivate()
    }()

    private init() {}

    // ── Local persist (fast, survives crash) ──────────────────────────────
    func save() {
        if let data = try? JSONEncoder().encode(talentProfile) {
            UserDefaults.standard.set(data, forKey: "ts_talent_profile")
        }
        if let data = try? JSONEncoder().encode(privateProfile) {
            UserDefaults.standard.set(data, forKey: "ts_talent_private")
        }
    }

    // ── Update in-memory + UserDefaults (sync) ────────────────────────────
    func update(_ profile: TalentProfile) {
        talentProfile = profile
        save()
    }

    // ── Update + push to Firestore (async, fire-and-forget safe) ──────────
    // Callers that already save via FirebaseService.saveTalentProfile()
    // can keep using update() alone. This method is for views that want
    // single-call convenience (e.g. MyProfileView field edits).
    func updateAndSync(_ profile: TalentProfile) {
        var p = profile
        p.fameTier = p.computedFameTier
        p.searchIndex = computeSearchIndex(for: p)
        update(p)
        Task {
            do {
                try await FirebaseService.shared.saveTalentProfile(p)
            } catch {
                print("⚠️ [ProfileStore] Firestore sync failed: \(error.localizedDescription)")
            }
        }
    }

    // ── Private profile save to Firestore ───────────────────────────────
    func savePrivateProfile() {
        if let data = try? JSONEncoder().encode(privateProfile) {
            UserDefaults.standard.set(data, forKey: "ts_talent_private")
        }
        Task {
            guard let uid = FirebaseService.shared.currentUserID else { return }
            do {
                let jsonData = try JSONEncoder().encode(privateProfile)
                if var dict = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                    let db = Firestore.firestore()
                    try await db.collection("talent_profiles_private").document(uid).setData(dict, merge: true)
                    print("✅ [ProfileStore] Private profile saved")
                }
            } catch {
                print("⚠️ [ProfileStore] Private profile Firestore sync failed: \(error.localizedDescription)")
            }
        }
    }

    // ── Load private profile from Firestore ─────────────────────────────
    func loadPrivateFromFirestore() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("talent_profiles_private").document(uid).getDocument(),
              doc.exists,
              let data = doc.data() else { return }

        let mutableData = Self.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: mutableData),
              let profile = try? JSONDecoder().decode(TalentProfilePrivate.self, from: jsonData) else { return }

        privateProfile = profile
        if let encoded = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(encoded, forKey: "ts_talent_private")
        }
        print("✅ [ProfileStore] Private profile loaded from Firestore")
    }

    // ── Search index computation ────────────────────────────────────────
    private func computeSearchIndex(for profile: TalentProfile) -> [String] {
        var tokens: [String] = []
        let addToken = { (s: String) in
            let lower = s.lowercased().trimmingCharacters(in: .whitespaces)
            if !lower.isEmpty { tokens.append(lower) }
        }
        addToken(profile.firstName)
        addToken(profile.lastName)
        if let stage = profile.stageName { addToken(stage) }
        if !profile.handle.isEmpty { addToken(profile.handle) }
        addToken(profile.cityOfResidence)
        for genre in profile.preferredGenres { addToken(genre.rawValue) }
        for arch in profile.archetypes { addToken(arch.rawValue) }
        return Array(Set(tokens))
    }

    // ── Self-tape shortcut ────────────────────────────────────────────────
    func updateSelfTape(url: String?, uploadedAt: Date?) {
        talentProfile.selfTapeVideoURL = url
        talentProfile.selfTapeUploadedAt = uploadedAt
        save()
        // Also sync to Firestore
        let snapshot = talentProfile
        Task {
            do {
                try await FirebaseService.shared.saveTalentProfile(snapshot)
            } catch {
                print("⚠️ [ProfileStore] SelfTape Firestore sync failed: \(error.localizedDescription)")
            }
        }
    }

    // ── Load from Firestore on login (replaces stale UserDefaults) ────────
    func loadFromFirestore() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("talent_profiles").document(uid).getDocument(),
              doc.exists,
              let data = doc.data() else { return }

        // Convert all Timestamps recursively to epoch seconds for JSONDecoder
        let mutableData = Self.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: mutableData),
              var profile  = try? JSONDecoder().decode(TalentProfile.self, from: jsonData) else { return }

        profile.fameTier = profile.computedFameTier
        update(profile)
        print("✅ [ProfileStore] Loaded from Firestore: \(uid)")

        // Also load private profile
        await loadPrivateFromFirestore()
    }

    /// Recursively converts all FIRTimestamp values to epoch seconds
    static func convertTimestamps(_ dict: [String: Any]) -> [String: Any] {
        var result = dict
        for (key, value) in result {
            if let ts = value as? Timestamp {
                result[key] = ts.dateValue().timeIntervalSince1970
            } else if let nested = value as? [String: Any] {
                result[key] = convertTimestamps(nested)
            } else if let array = value as? [[String: Any]] {
                result[key] = array.map { convertTimestamps($0) }
            } else if let array = value as? [Any] {
                result[key] = array.map { item -> Any in
                    if let ts = item as? Timestamp { return ts.dateValue().timeIntervalSince1970 }
                    if let d = item as? [String: Any] { return convertTimestamps(d) }
                    return item
                }
            }
        }
        return result
    }
}
