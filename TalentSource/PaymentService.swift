// PaymentService.swift
// TalentSource — Legacy compatibility shim
//
// ⚠️  DO NOT add business logic here.
// All purchase decisions go through PurchaseManager + EntitlementManager.
// This class exists only so existing views that reference `payment.hasProducerPro`
// continue to compile and respond to state changes.
//
// HOW IT WORKS:
//   EntitlementManager.syncToPaymentService() pushes state here on every change.
//   Views observing @EnvironmentObject PaymentService will update automatically.

import Foundation
import Combine

// Keep PurchaseProduct for paywall display strings
enum PurchaseProduct: String, CaseIterable, Identifiable {
    case producerPremiumMonthly = "producer_premium_monthly"
    case producerPremiumYearly  = "producer_premium_yearly"
    case boostSmall             = "producer_boost_credits_small"
    case boostMedium            = "producer_boost_credits_medium"
    case boostLarge             = "producer_boost_credits_large"
    case viewersAccess          = "talent_viewers_24h"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .producerPremiumMonthly: return "Producer Pro — Monthly"
        case .producerPremiumYearly:  return "Producer Pro — Yearly"
        case .boostSmall:             return "3 Boost Credits"
        case .boostMedium:            return "7 Boost Credits"
        case .boostLarge:             return "20 Boost Credits"
        case .viewersAccess:          return "View Profile Visitors (24h)"
        }
    }

    var icon: String {
        switch self {
        case .producerPremiumMonthly, .producerPremiumYearly: return "crown.fill"
        case .boostSmall, .boostMedium, .boostLarge:          return "bolt.fill"
        case .viewersAccess:                                   return "eye.circle.fill"
        }
    }

    var features: [String] {
        switch self {
        case .producerPremiumMonthly, .producerPremiumYearly:
            return [
                lz("feat_search_advanced"),
                lz("feat_full_profile"),
                lz("feat_messaging"),
                lz("feat_ai_casting"),
                lz("feat_unlimited_shortlist"),
                lz("feat_cancel_anytime")
            ]
        case .boostSmall:  return ["3 boost credits", "Apply to any casting call", "Boosts last 7 days each"]
        case .boostMedium: return ["7 boost credits", "Apply to any casting call", "Boosts last 7 days each"]
        case .boostLarge:  return ["20 boost credits", "Apply to any casting call", "Boosts last 7 days each"]
        case .viewersAccess: return ["See who viewed your profile", "Producer names & companies", "24-hour access window"]
        }
    }
}

// MARK: - PaymentService (shim)

@MainActor
final class PaymentService: ObservableObject {

    static let shared = PaymentService()
    private init() {}

    // Driven by EntitlementManager.syncToPaymentService()
    // ⚠️ DEBUG: tüm premium özellikler açık — release'de gerçek değer kullanılır
    @Published var hasProducerPro:  Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()
    @Published var hasTalentMedia:  Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()
    @Published var isPurchasing:    Bool = false
    @Published var purchaseError:   String?

    // ── Convenience passthrough to EntitlementManager ─────────────────────

    var boostCredits: Int   { EntitlementManager.shared.producerBoostCredits }
    var viewersActive: Bool { EntitlementManager.shared.isTalentViewersActive }
    var viewersUntil: Date? { EntitlementManager.shared.talentViewersAccessUntil }

    // ── Admin + sign-out ──────────────────────────────────────────────────

    func grantAdminAccess() {
        EntitlementManager.shared.grantAdminAccess()
    }

    func resetForSignOut() {
        EntitlementManager.shared.resetForSignOut()
    }

    // ── Legacy purchase shim (routes to PurchaseManager) ─────────────────

    func purchase(_ productID: String) async -> Bool {
        isPurchasing   = true
        purchaseError  = nil
        defer { isPurchasing = false }

        let outcome = await PurchaseManager.shared.purchase(productID)
        switch outcome {
        case .success:      return true
        case .userCancelled: return false
        case .pending:
            purchaseError = "Purchase pending approval."
            return false
        case .failed(let msg):
            purchaseError = msg
            return false
        }
    }

    func restorePurchases() async {
        isPurchasing = true
        defer { isPurchasing = false }
        await PurchaseManager.shared.restorePurchases()
    }

    // Keep for demo/testing builds
    func demoTogglePremium() {
        hasProducerPro = !hasProducerPro
        hasTalentMedia = hasProducerPro
    }
}
