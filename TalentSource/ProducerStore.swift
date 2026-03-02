// ProducerStore.swift
// TalentSource — Single source of truth for current producer profile
// Mirrors ProfileStore pattern for the producer side

import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class ProducerStore: ObservableObject {
    static let shared = ProducerStore()

    @Published var producerProfile: ProducerProfile = {
        if let data = UserDefaults.standard.data(forKey: "ts_producer_profile"),
           let saved = try? JSONDecoder().decode(ProducerProfile.self, from: data) {
            return saved
        }
        return ProducerProfile()
    }()

    @Published var privateProfile: ProducerProfilePrivate = {
        if let data = UserDefaults.standard.data(forKey: "ts_producer_private"),
           let saved = try? JSONDecoder().decode(ProducerProfilePrivate.self, from: data) {
            return saved
        }
        return ProducerProfilePrivate()
    }()

    private init() {}

    // ── Local persist (fast, survives crash) ──────────────────────────────
    func save() {
        if let data = try? JSONEncoder().encode(producerProfile) {
            UserDefaults.standard.set(data, forKey: "ts_producer_profile")
        }
        if let data = try? JSONEncoder().encode(privateProfile) {
            UserDefaults.standard.set(data, forKey: "ts_producer_private")
        }
    }

    // ── Update in-memory + UserDefaults (sync) ────────────────────────────
    func update(_ profile: ProducerProfile) {
        producerProfile = profile
        save()
    }

    // ── Update + push to Firestore (async, fire-and-forget safe) ──────────
    func updateAndSync(_ profile: ProducerProfile) {
        var p = profile
        p.updatedAt = Date()
        update(p)
        Task {
            do {
                try await FirebaseService.shared.saveProducerProfile(p)
            } catch {
                print("⚠️ [ProducerStore] Firestore sync failed: \(error.localizedDescription)")
            }
        }
    }

    // ── Private profile save to Firestore ───────────────────────────────
    func savePrivateProfile() {
        if let data = try? JSONEncoder().encode(privateProfile) {
            UserDefaults.standard.set(data, forKey: "ts_producer_private")
        }
        Task {
            guard let uid = FirebaseService.shared.currentUserID else { return }
            do {
                let jsonData = try JSONEncoder().encode(privateProfile)
                if let dict = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                    let db = Firestore.firestore()
                    try await db.collection("producer_profiles_private").document(uid).setData(dict, merge: true)
                    print("✅ [ProducerStore] Private profile saved")
                }
            } catch {
                print("⚠️ [ProducerStore] Private profile Firestore sync failed: \(error.localizedDescription)")
            }
        }
    }

    // ── Load private profile from Firestore ─────────────────────────────
    func loadPrivateFromFirestore() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("producer_profiles_private").document(uid).getDocument(),
              doc.exists,
              let data = doc.data() else { return }

        let mutableData = ProfileStore.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: mutableData),
              let profile = try? JSONDecoder().decode(ProducerProfilePrivate.self, from: jsonData) else { return }

        privateProfile = profile
        if let encoded = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(encoded, forKey: "ts_producer_private")
        }
        print("✅ [ProducerStore] Private profile loaded from Firestore")
    }

    // ── Load from Firestore on login ────────────────────────────────────
    func loadFromFirestore() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("producers").document(uid).getDocument(),
              doc.exists,
              let data = doc.data() else { return }

        let mutableData = ProfileStore.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: mutableData),
              var profile = try? JSONDecoder().decode(ProducerProfile.self, from: jsonData) else { return }

        profile.id = uid
        update(profile)
        print("✅ [ProducerStore] Loaded from Firestore: \(uid)")

        await loadPrivateFromFirestore()
    }

    // ── Reset on sign-out ───────────────────────────────────────────────
    func resetForSignOut() {
        producerProfile = ProducerProfile()
        privateProfile = ProducerProfilePrivate()
        UserDefaults.standard.removeObject(forKey: "ts_producer_profile")
        UserDefaults.standard.removeObject(forKey: "ts_producer_private")
    }
}
