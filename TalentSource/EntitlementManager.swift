// EntitlementManager.swift
// TalentSource — Single source of truth for all entitlements
//
// All UI gating reads ONLY from this class. Never read from UserDefaults or
// PaymentService directly for access control — use EntitlementManager.
//
// ARCHITECTURE:
//   PurchaseManager  →  processes StoreKit transactions
//   EntitlementManager  →  derives/persists state  →  Firestore + UserDefaults
//   PaymentService  →  thin shim that mirrors EntitlementManager for legacy views
//
// FIRESTORE SCHEMA:
//   users/{uid}/entitlements:
//     producerPremiumActive: Bool
//     producerPremiumProductID: String   // "monthly" or "yearly"
//     producerPremiumExpiresAt: Timestamp?
//     boostCredits: Int
//     talentViewersAccessUntil: Timestamp?
//     lastVerifiedAt: Timestamp
//
//   castingCalls/{callID}:
//     isBoosted: Bool
//     boostedAt: Timestamp
//     boostExpiresAt: Timestamp
//     boostedBy: String   // producerUID

import StoreKit
import FirebaseFirestore
import Foundation

// MARK: - EntitlementManager

@MainActor
final class EntitlementManager: ObservableObject {

    static let shared = EntitlementManager()
    private init() { loadFromLocal() }

    // ── Published state (all gating reads from here) ──────────────────────
    @Published private(set) var isProducerPremiumActive: Bool    = false
    @Published private(set) var producerPremiumExpiresAt: Date?  = nil
    @Published private(set) var producerBoostCredits: Int        = 0
    @Published private(set) var talentViewersAccessUntil: Date?  = nil

    /// True if 24h viewers window is still open
    var isTalentViewersActive: Bool {
        guard let until = talentViewersAccessUntil else { return false }
        return until > Date()
    }

    /// Remaining time string for viewers access
    var viewersAccessRemainingText: String? {
        guard let until = talentViewersAccessUntil, until > Date() else { return nil }
        let diff = until.timeIntervalSince(Date())
        let hours   = Int(diff) / 3600
        let minutes = (Int(diff) % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m remaining" }
        return "\(minutes) minutes remaining"
    }

    // ── UserDefaults keys (local cache) ───────────────────────────────────
    private let kPremiumActive   = "ts_ent_premium_active"
    private let kPremiumExpires  = "ts_ent_premium_expires"
    private let kBoostCredits    = "ts_ent_boost_credits"
    private let kViewersUntil    = "ts_ent_viewers_until"

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Transaction Processing (called by PurchaseManager)
    // ─────────────────────────────────────────────────────────────────────

    func processTransaction(_ transaction: StoreKit.Transaction) async {
        switch transaction.productID {

        // ── Producer Premium subscription ─────────────────────────────
        case TSProductID.premiumMonthly, TSProductID.premiumYearly:
            await processPremiumTransaction(transaction)

        // ── Boost credits (consumable) ─────────────────────────────────
        case TSProductID.boostSmall, TSProductID.boostMedium, TSProductID.boostLarge:
            await processBoostCreditsPurchase(transaction)

        // ── Talent viewers 24h access (non-consumable) ────────────────
        case TSProductID.viewersAccess:
            await processViewersAccess(transaction)

        default:
            print("⚠️ [Entitlement] Unknown productID: \(transaction.productID)")
        }

        // Mirror state to legacy PaymentService shim
        syncToPaymentService()
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: App Launch — Reconcile with StoreKit
    // ─────────────────────────────────────────────────────────────────────

    /// Call on every app foreground. Verifies subscriptions with App Store.
    func refreshOnLaunch() async {
        await refreshPremiumStatus()
        syncToPaymentService()
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Producer Premium
    // ─────────────────────────────────────────────────────────────────────

    private func processPremiumTransaction(_ transaction: StoreKit.Transaction) async {
        // StoreKit 2 auto-renewable subscriptions: revocationDate = nil means active
        let isActive = transaction.revocationDate == nil &&
                       (transaction.expirationDate ?? .distantFuture) > Date()

        update(premiumActive: isActive, premiumExpires: transaction.expirationDate)

        await writeEntitlementsToFirestore()
        print("✅ [Entitlement] Producer Premium: \(isActive ? "active" : "inactive")")
    }

    private func refreshPremiumStatus() async {
        // Query all current entitlements — auto-renewable subscription
        var foundActive = false
        var expiry: Date? = nil

        for await result in StoreKit.Transaction.currentEntitlements {
            guard let tx = result.payloadValue else { continue }
            guard [TSProductID.premiumMonthly, TSProductID.premiumYearly].contains(tx.productID) else { continue }
            if tx.revocationDate == nil, (tx.expirationDate ?? .distantFuture) > Date() {
                foundActive = true
                expiry      = tx.expirationDate
                break
            }
        }

        update(premiumActive: foundActive, premiumExpires: expiry)
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Boost Credits
    // ─────────────────────────────────────────────────────────────────────

    private func processBoostCreditsPurchase(_ transaction: StoreKit.Transaction) async {
        let credits = TSProductID.boostCredits(for: transaction.productID)
        guard credits > 0 else { return }

        let newBalance = producerBoostCredits + credits
        setBoostCredits(newBalance)
        await writeEntitlementsToFirestore()
        print("✅ [Entitlement] Boost credits +\(credits) → total: \(newBalance)")
    }

    /// Spend 1 boost credit on a casting call. Returns false if no credits.
    func spendBoostCredit(for callID: String, producerUID: String) async -> Bool {
        guard producerBoostCredits > 0 else { return false }

        let newBalance = producerBoostCredits - 1
        setBoostCredits(newBalance)

        // Write boost to Firestore casting call document
        await writeBoostToFirestore(callID: callID, producerUID: producerUID)
        await writeEntitlementsToFirestore()

        print("✅ [Entitlement] Boost credit spent. Remaining: \(newBalance)")
        return true
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Talent Viewers 24h Access
    // ─────────────────────────────────────────────────────────────────────

    private func processViewersAccess(_ transaction: StoreKit.Transaction) async {
        // Grant 24 hours from purchase time (not from now — handles restore)
        let purchaseTime  = transaction.purchaseDate
        let accessUntil   = purchaseTime.addingTimeInterval(24 * 3600)

        // Only extend if purchase is recent (within 24h window)
        if accessUntil > Date() {
            setViewersUntil(accessUntil)
            await writeEntitlementsToFirestore()
            print("✅ [Entitlement] Viewers access until: \(accessUntil)")
        } else {
            // Expired purchase — clear access
            setViewersUntil(nil)
            print("⚠️ [Entitlement] Viewers purchase is older than 24h — access expired")
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Admin / Testing
    // ─────────────────────────────────────────────────────────────────────

    func grantAdminAccess() {
        update(premiumActive: true, premiumExpires: Date().addingTimeInterval(365 * 24 * 3600))
        setBoostCredits(99)
        setViewersUntil(Date().addingTimeInterval(24 * 3600))
        syncToPaymentService()
    }

    func resetForSignOut() {
        update(premiumActive: false, premiumExpires: nil)
        setBoostCredits(0)
        setViewersUntil(nil)
        syncToPaymentService()
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: State Setters + Persistence
    // ─────────────────────────────────────────────────────────────────────

    private func update(premiumActive: Bool, premiumExpires: Date?) {
        isProducerPremiumActive   = premiumActive
        producerPremiumExpiresAt  = premiumExpires
        UserDefaults.standard.set(premiumActive, forKey: kPremiumActive)
        if let exp = premiumExpires {
            UserDefaults.standard.set(exp.timeIntervalSince1970, forKey: kPremiumExpires)
        } else {
            UserDefaults.standard.removeObject(forKey: kPremiumExpires)
        }
    }

    private func setBoostCredits(_ n: Int) {
        producerBoostCredits = max(0, n)
        UserDefaults.standard.set(producerBoostCredits, forKey: kBoostCredits)
    }

    private func setViewersUntil(_ date: Date?) {
        talentViewersAccessUntil = date
        if let d = date {
            UserDefaults.standard.set(d.timeIntervalSince1970, forKey: kViewersUntil)
        } else {
            UserDefaults.standard.removeObject(forKey: kViewersUntil)
        }
    }

    private func loadFromLocal() {
        isProducerPremiumActive = UserDefaults.standard.bool(forKey: kPremiumActive)
        let expEpoch = UserDefaults.standard.double(forKey: kPremiumExpires)
        producerPremiumExpiresAt = expEpoch > 0 ? Date(timeIntervalSince1970: expEpoch) : nil

        // Validate cached premium hasn't expired locally
        if let exp = producerPremiumExpiresAt, exp < Date() {
            isProducerPremiumActive  = false
            producerPremiumExpiresAt = nil
        }

        producerBoostCredits = UserDefaults.standard.integer(forKey: kBoostCredits)

        let viewersEpoch = UserDefaults.standard.double(forKey: kViewersUntil)
        if viewersEpoch > 0 {
            let date = Date(timeIntervalSince1970: viewersEpoch)
            talentViewersAccessUntil = date > Date() ? date : nil
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Firestore Sync
    // ─────────────────────────────────────────────────────────────────────

    private func writeEntitlementsToFirestore() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        var data: [String: Any] = [
            "producerPremiumActive":    isProducerPremiumActive,
            "boostCredits":             producerBoostCredits,
            "lastVerifiedAt":           FieldValue.serverTimestamp()
        ]
        if let exp = producerPremiumExpiresAt {
            data["producerPremiumExpiresAt"] = Timestamp(date: exp)
        }
        if let v = talentViewersAccessUntil {
            data["talentViewersAccessUntil"] = Timestamp(date: v)
        }
        try? await db.collection("users").document(uid).collection("entitlements")
            .document("current").setData(data, merge: true)
        print("✅ [Entitlement] Firestore synced for uid: \(uid)")
    }

    private func writeBoostToFirestore(callID: String, producerUID: String) async {
        let expiresAt = Date().addingTimeInterval(7 * 24 * 3600) // 7-day boost
        let db = Firestore.firestore()
        try? await db.collection("castingCalls").document(callID).updateData([
            "isBoosted":        true,
            "boostedAt":        FieldValue.serverTimestamp(),
            "boostExpiresAt":   Timestamp(date: expiresAt),
            "boostedBy":        producerUID,
            "boostRankWeight":  100
        ])
        print("✅ [Entitlement] Boost written for call: \(callID)")
    }

    /// Fetch entitlements from Firestore on launch (multi-device sync)
    /// Fetches ONLY consumable/time-limited state from Firestore (boost credits, viewers access).
    /// IMPORTANT: Premium subscription status is intentionally NOT read from Firestore here.
    ///            Premium is exclusively derived from StoreKit via refreshPremiumStatus().
    ///            Reading premium from Firestore would allow anyone who can edit the document
    ///            to unlock the subscription without a real purchase.
    func fetchFromFirestore() async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        guard let doc = try? await db.collection("users").document(uid)
            .collection("entitlements").document("current").getDocument(),
              doc.exists else { return }

        // Consumables only — Firestore is the source of truth for credits & time-limited access
        let creditsBalance = doc.data()?["boostCredits"] as? Int ?? 0
        let viewersTS      = doc.data()?["talentViewersAccessUntil"] as? Timestamp

        setBoostCredits(creditsBalance)
        setViewersUntil(viewersTS?.dateValue())
        // Premium status is NOT applied here — StoreKit is sole authority.
        // refreshOnLaunch() already ran before this and set the correct premium state.
        syncToPaymentService()
        print("✅ [Entitlement] Firestore fetched credits/viewers for: \(uid)")
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Legacy PaymentService Bridge
    // Mirrors state to PaymentService so existing views don't need rewrites.
    // ─────────────────────────────────────────────────────────────────────

    func syncToPaymentService() {
        #if DEBUG
        // Debug build'de premium her zaman açık — StoreKit olmadan test için
        Task { @MainActor in
            PaymentService.shared.hasProducerPro = true
            PaymentService.shared.hasTalentMedia = true
        }
        #else
        Task { @MainActor in
            PaymentService.shared.hasProducerPro  = isProducerPremiumActive
            PaymentService.shared.hasTalentMedia  = isProducerPremiumActive
        }
        #endif
    }
}

// MARK: - VerificationResult helper

extension VerificationResult where SignedType == StoreKit.Transaction {
    var payloadValue: StoreKit.Transaction? {
        switch self {
        case .verified(let val): return val
        case .unverified: return nil
        }
    }
}
