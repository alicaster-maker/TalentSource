// AnalyticsService.swift
// TalentSource — Daily Analytics Tracking Service

import Foundation
import FirebaseFirestore

// MARK: - Daily Metric Model

struct DailyMetric: Identifiable, Codable {
    var id: String { dateString }
    var dateString: String = ""           // "YYYY-MM-DD"
    var date: Date = Date()
    var profileViews: Int = 0
    var saves: Int = 0
    var followsGained: Int = 0
    var discoveryImpressions: Int = 0
    var castingViews: Int = 0
    var invitesSent: Int = 0

    /// Convenience: parse dateString → Date
    var parsedDate: Date {
        Self.dateFormatter.date(from: dateString) ?? date
    }

    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}

// MARK: - Analytics Service

@MainActor
final class AnalyticsService: ObservableObject {
    static let shared = AnalyticsService()
    private init() {}

    @Published var metrics: [DailyMetric] = []
    @Published var isLoading = false

    private let cacheKey = "ts_daily_analytics"
    private let cacheTimestampKey = "ts_daily_analytics_ts"
    private let cacheTTL: TimeInterval = 300 // 5 min

    // MARK: - Today's Key

    private var todayKey: String {
        DailyMetric.dateFormatter.string(from: Date())
    }

    // MARK: - Generic Track (fire-and-forget)

    func track(_ metric: String, for userID: String, by amount: Int = 1) {
        guard !userID.isEmpty else { return }
        let db = Firestore.firestore()
        let ref = db.collection("users").document(userID)
            .collection("dailyAnalytics").document(todayKey)

        ref.setData([
            metric: FieldValue.increment(Int64(amount)),
            "date": Timestamp(date: Date())
        ], merge: true) { error in
            if let error {
                print("⚠️ [Analytics] Track \(metric) failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Convenience Track Methods

    func trackProfileView(talentID: String) {
        track("profileViews", for: talentID)
    }

    func trackSave(talentID: String) {
        track("saves", for: talentID)
    }

    func trackUnsave(talentID: String) {
        track("saves", for: talentID, by: -1)
    }

    func trackFollowGained(talentID: String) {
        track("followsGained", for: talentID)
    }

    func trackInviteSent(producerID: String) {
        track("invitesSent", for: producerID)
    }

    func trackCastingView(producerID: String) {
        track("castingViews", for: producerID)
    }

    func trackDiscoveryImpression(producerID: String) {
        track("discoveryImpressions", for: producerID)
    }

    /// Track profile view in both daily analytics and legacy counters
    func trackProfileViewWithLegacy(talentID: String) {
        trackProfileView(talentID: talentID)
        // Also increment legacy counters on talent_profiles document
        let db = Firestore.firestore()
        db.collection("talent_profiles").document(talentID).updateData([
            "profileViews": FieldValue.increment(Int64(1)),
            "profileViews30d": FieldValue.increment(Int64(1))
        ]) { error in
            if let error {
                print("⚠️ [Analytics] Legacy counter update failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Fetch Metrics

    func fetchMetrics(for uid: String, days: Int = 30) async {
        guard !uid.isEmpty else { return }

        // Check UserDefaults cache
        if let cached = loadCachedMetrics(), !cached.isEmpty {
            metrics = cached
        }

        isLoading = true
        defer { isLoading = false }

        let db = Firestore.firestore()
        let calendar = Calendar.current
        guard let startDate = calendar.date(byAdding: .day, value: -days, to: Date()) else { return }
        let startKey = DailyMetric.dateFormatter.string(from: startDate)

        do {
            let snap = try await db.collection("users").document(uid)
                .collection("dailyAnalytics")
                .whereField(FieldPath.documentID(), isGreaterThanOrEqualTo: startKey)
                .order(by: FieldPath.documentID())
                .getDocuments()

            var fetched: [DailyMetric] = []
            for doc in snap.documents {
                let data = doc.data()
                var m = DailyMetric()
                m.dateString = doc.documentID
                m.profileViews = data["profileViews"] as? Int ?? 0
                m.saves = data["saves"] as? Int ?? 0
                m.followsGained = data["followsGained"] as? Int ?? 0
                m.discoveryImpressions = data["discoveryImpressions"] as? Int ?? 0
                m.castingViews = data["castingViews"] as? Int ?? 0
                m.invitesSent = data["invitesSent"] as? Int ?? 0
                if let ts = data["date"] as? Timestamp {
                    m.date = ts.dateValue()
                } else {
                    m.date = m.parsedDate
                }
                fetched.append(m)
            }

            metrics = fetched
            cacheMetrics(fetched)
        } catch {
            print("⚠️ [Analytics] Fetch failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Cache Helpers

    private func cacheMetrics(_ metrics: [DailyMetric]) {
        guard let data = try? JSONEncoder().encode(metrics) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: cacheTimestampKey)
    }

    private func loadCachedMetrics() -> [DailyMetric]? {
        let ts = UserDefaults.standard.double(forKey: cacheTimestampKey)
        guard ts > 0, Date().timeIntervalSince1970 - ts < cacheTTL else { return nil }
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode([DailyMetric].self, from: data)
    }

    // MARK: - Sign Out

    func resetForSignOut() {
        metrics = []
        UserDefaults.standard.removeObject(forKey: cacheKey)
        UserDefaults.standard.removeObject(forKey: cacheTimestampKey)
    }
}
