// PurchaseManager.swift
// TalentSource — StoreKit 2 purchase pipeline
//
// PRODUCT TYPE DECISIONS:
//   producer_premium_monthly/yearly → Auto-renewable subscription
//     • Best for recurring revenue, handles billing retry & grace period automatically
//   producer_boost_credits_* → Consumable
//     • Credits model: user buys packs, spends per call. Simpler than per-call non-consumable.
//     • No restore needed (consumables aren't restored — credits are tracked in Firestore)
//   talent_viewers_24h → Non-consumable (single App Store product)
//     • StoreKit issues the transaction once; we enforce the 24h window server-side (Firestore).
//     • "Restore" will re-enable if Firestore timestamp is still valid.
//     • NOT a non-renewing subscription (avoids extra review complexity for simple 24h)
//
// ACTIVATION:
//   • Add StoreKit to target capabilities in Xcode
//   • Add Products.storekit file for testing in simulator (see integration guide)
//   • Replace placeholder product IDs in TSProductID with your App Store Connect IDs

import StoreKit
import Foundation

// MARK: - Product IDs

enum TSProductID {
    // Auto-renewable subscriptions
    static let premiumMonthly  = "producer_premium_monthly"
    static let premiumYearly   = "producer_premium_yearly"

    // Consumable credit packs (boost credits)
    static let boostSmall      = "producer_boost_credits_small"   // 3 credits  — $4.99
    static let boostMedium     = "producer_boost_credits_medium"  // 7 credits  — $9.99
    static let boostLarge      = "producer_boost_credits_large"   // 20 credits — $19.99

    // Non-consumable (one-time purchase; 24h window enforced in Firestore)
    static let viewersAccess   = "talent_viewers_24h"

    static var allIDs: Set<String> {
        [premiumMonthly, premiumYearly,
         boostSmall, boostMedium, boostLarge,
         viewersAccess]
    }

    // Credits granted per pack
    static func boostCredits(for id: String) -> Int {
        switch id {
        case boostSmall:  return 3
        case boostMedium: return 7
        case boostLarge:  return 20
        default:          return 0
        }
    }
}

// MARK: - Purchase Result

enum PurchaseOutcome: Equatable {
    case success
    case userCancelled
    case pending      // awaiting parental approval / SCA
    case failed(String)
}

// MARK: - PurchaseManager

@MainActor
final class PurchaseManager: ObservableObject {

    static let shared = PurchaseManager()
    private init() {}

    // ── Loaded products from App Store ───────────────────────────────────
    @Published private(set) var products: [Product] = []
    @Published private(set) var isLoading            = false
    @Published private(set) var loadError: String?

    // ── Transaction listener (must be retained for lifecycle of app) ──────
    private var transactionListenerTask: Task<Void, Error>?

    // ─────────────────────────────────────────────────────────────────────
    // MARK: App Lifecycle
    // ─────────────────────────────────────────────────────────────────────

    /// Call from TalentSourceApp.init() or onAppear of root view.
    func start() {
        transactionListenerTask?.cancel()
        transactionListenerTask = listenForTransactions()
        Task { await loadProducts() }
    }

    func stop() {
        transactionListenerTask?.cancel()
        transactionListenerTask = nil
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Load Products
    // ─────────────────────────────────────────────────────────────────────

    func loadProducts() async {
        isLoading   = true
        loadError   = nil
        defer { isLoading = false }

        do {
            let fetched = try await Product.products(for: TSProductID.allIDs)
            products    = fetched.sorted { $0.price < $1.price }
        } catch {
            loadError = error.localizedDescription
            print("⚠️ [StoreKit] Product load failed: \(error)")
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Purchase
    // ─────────────────────────────────────────────────────────────────────

    func purchase(_ productID: String) async -> PurchaseOutcome {
        guard let product = products.first(where: { $0.id == productID }) else {
            // Products not yet loaded — attempt to load and retry once
            await loadProducts()
            guard let retried = products.first(where: { $0.id == productID }) else {
                return .failed("Product not available. Check your internet connection.")
            }
            return await purchase(retried)
        }
        return await purchase(product)
    }

    private func purchase(_ product: Product) async -> PurchaseOutcome {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await EntitlementManager.shared.processTransaction(transaction)
                await transaction.finish()
                return .success

            case .userCancelled:
                return .userCancelled

            case .pending:
                return .pending

            @unknown default:
                return .failed("Unknown purchase state.")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Restore Purchases
    // ─────────────────────────────────────────────────────────────────────

    func restorePurchases() async {
        // StoreKit 2: sync brings latest entitlements from App Store
        try? await AppStore.sync()
        // Re-process all current transactions
        for await result in Transaction.currentEntitlements {
            if let transaction = try? checkVerified(result) {
                await EntitlementManager.shared.processTransaction(transaction)
                await transaction.finish()
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Transaction Listener
    // ─────────────────────────────────────────────────────────────────────

    private func listenForTransactions() -> Task<Void, Error> {
        Task.detached {
            for await result in Transaction.updates {
                do {
                    let transaction = try await MainActor.run {
                        try self.checkVerified(result)
                    }
                    await EntitlementManager.shared.processTransaction(transaction)
                    await transaction.finish()
                } catch {
                    print("⚠️ [StoreKit] Transaction verification failed: \(error)")
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Helpers
    // ─────────────────────────────────────────────────────────────────────

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw error
        case .verified(let safe):
            return safe
        }
    }

    /// Convenience: return product by ID
    func product(_ id: String) -> Product? {
        products.first { $0.id == id }
    }

    /// Formatted price string e.g. "$9.99"
    func priceString(for id: String) -> String {
        product(id)?.displayPrice ?? "--"
    }
}
