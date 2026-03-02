// PaywallViews.swift
// TalentSource — All three paywall/purchase UI components
//
//   1. ProducerPremiumPaywall  — Producer Pro monthly/yearly subscription
//   2. BoostCreditsPaywall     — Consumable credit packs for casting call boosts
//   3. TalentViewersPaywall    — 24-hour viewer identity unlock

import SwiftUI
import StoreKit

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - 1. Producer Premium Paywall
// ─────────────────────────────────────────────────────────────────────────────

struct ProducerPremiumPaywall: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var pm    = PurchaseManager.shared
    @StateObject private var ents  = EntitlementManager.shared

    @State private var selectedPlan: String = TSProductID.premiumYearly
    @State private var outcome: PurchaseOutcome? = nil
    @State private var isPurchasing = false

    private var monthlyProduct: Product? { pm.product(TSProductID.premiumMonthly) }
    private var yearlyProduct:  Product? { pm.product(TSProductID.premiumYearly)  }

    private var yearlyMonthlyCost: String {
        guard let y = yearlyProduct else { return "" }
        let monthly = y.price / 12
        return y.priceFormatStyle.format(monthly)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Header
                        VStack(spacing: TSTheme.Spacing.md) {
                            ZStack {
                                Circle().fill(TSTheme.accent.opacity(0.12)).frame(width: 90, height: 90)
                                Image(systemName: "crown.fill")
                                    .font(.system(size: 44))
                                    .foregroundStyle(TSTheme.accentGradient)
                            }
                            Text("Producer Pro")
                                .font(TSTheme.Font.title)
                                .foregroundColor(TSTheme.textPrimary)
                            Text("Unlock the full casting experience")
                                .font(TSTheme.Font.body)
                                .foregroundColor(TSTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, TSTheme.Spacing.xl)

                        // Feature list
                        featuresCard

                        // Plan picker
                        planPicker

                        // Purchase button
                        purchaseButton

                        // Restore
                        Button {
                            Task { await PurchaseManager.shared.restorePurchases() }
                        } label: {
                            Text("Restore Purchases")
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.textTertiary)
                        }

                        legalText

                        Spacer().frame(height: 20)
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl)
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(TSTheme.textTertiary)
                            .font(.system(size: 20))
                    }
                }
            }
        }
        .presentationDetents([.large])
        .alert("Purchase Error", isPresented: Binding(
            get: { if case .failed = outcome { return true }; return false },
            set: { if !$0 { outcome = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            if case .failed(let msg) = outcome { Text(msg) }
        }
    }

    private var featuresCard: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            ForEach([
                ("magnifyingglass.circle.fill",  "Advanced talent search & filters"),
                ("person.crop.rectangle.stack",  "Full talent profiles + headshots"),
                ("bubble.left.and.bubble.right.fill", "Unlimited messaging"),
                ("cpu.fill",                     "AI casting assistant"),
                ("heart.fill",                   "Unlimited shortlist"),
                ("film.fill",                    "Casting call analytics"),
            ], id: \.0) { icon, text in
                HStack(spacing: TSTheme.Spacing.md) {
                    Image(systemName: icon)
                        .foregroundColor(TSTheme.accent)
                        .frame(width: 22)
                    Text(text)
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.textPrimary)
                    Spacer()
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(TSTheme.success)
                }
            }
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private var planPicker: some View {
        VStack(spacing: TSTheme.Spacing.sm) {
            // Yearly (default — best value)
            planCard(
                id: TSProductID.premiumYearly,
                title: "Yearly",
                badge: "Best Value",
                price: pm.priceString(for: TSProductID.premiumYearly),
                sub: "Only \(yearlyMonthlyCost)/mo, billed annually"
            )
            // Monthly
            planCard(
                id: TSProductID.premiumMonthly,
                title: "Monthly",
                badge: nil,
                price: pm.priceString(for: TSProductID.premiumMonthly),
                sub: "Billed monthly, cancel anytime"
            )
        }
    }

    @ViewBuilder
    private func planCard(id: String, title: String, badge: String?,
                          price: String, sub: String) -> some View {
        let selected = selectedPlan == id
        Button { selectedPlan = id } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(TSTheme.Font.headline)
                            .foregroundColor(selected ? TSTheme.textPrimary : TSTheme.textSecondary)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 9, weight: .black))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(TSTheme.accent)
                                .cornerRadius(TSTheme.Radius.full)
                        }
                    }
                    Text(sub)
                        .font(TSTheme.Font.micro)
                        .foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
                Text(price)
                    .font(TSTheme.Font.title2).fontWeight(.bold)
                    .foregroundColor(selected ? TSTheme.accent : TSTheme.textSecondary)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(TSTheme.accent)
                }
            }
            .padding(TSTheme.Spacing.lg)
            .background(selected ? TSTheme.accent.opacity(0.08) : TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(selected ? TSTheme.accent : TSTheme.border,
                        lineWidth: selected ? 1.5 : 0.5))
        }
    }

    private var purchaseButton: some View {
        Button {
            Task {
                isPurchasing = true
                outcome = await PurchaseManager.shared.purchase(selectedPlan)
                isPurchasing = false
                if outcome == .success { dismiss() }
            }
        } label: {
            Group {
                if isPurchasing {
                    ProgressView().tint(.white)
                } else if ents.isProducerPremiumActive {
                    Label("Already Active", systemImage: "checkmark.circle.fill")
                        .fontWeight(.semibold)
                } else {
                    Text("Start Pro Access")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 52)
        }
        .buttonStyle(GlowButtonStyle())
        .disabled(isPurchasing || ents.isProducerPremiumActive)
    }

    private var legalText: some View {
        Text("Subscriptions renew automatically unless cancelled at least 24 hours before the end of the period. Manage in App Store settings.")
            .font(.system(size: 10))
            .foregroundColor(TSTheme.textTertiary.opacity(0.6))
            .multilineTextAlignment(.center)
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - 2. Boost Credits Paywall
// ─────────────────────────────────────────────────────────────────────────────

struct BoostCreditsPaywall: View {
    let castingCall: CastingCall
    var onBoostApplied: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @StateObject private var pm   = PurchaseManager.shared
    @StateObject private var ents = EntitlementManager.shared

    @State private var selectedPackID: String = TSProductID.boostMedium
    @State private var isPurchasing   = false
    @State private var isApplying     = false
    @State private var outcome: PurchaseOutcome? = nil
    @State private var boostApplied   = false

    private let creditPacks: [(id: String, label: String, credits: Int, badge: String?)] = [
        (TSProductID.boostSmall,  "Starter Pack",    3,  nil),
        (TSProductID.boostMedium, "Popular Pack",    7,  "Most Popular"),
        (TSProductID.boostLarge,  "Power Pack",     20,  "Best Value"),
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        if boostApplied {
                            successView
                        } else {
                            headerSection
                            creditsBalanceSection
                            if ents.producerBoostCredits > 0 {
                                applyExistingSection
                            }
                            packPickerSection
                            purchaseSection
                        }
                        Spacer().frame(height: 20)
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl)
                    .padding(.top, TSTheme.Spacing.xl)
                }
            }
            .navigationTitle("Boost Listing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var successView: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            Spacer()
            Image(systemName: "bolt.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(TSTheme.accentGradient)
            Text("Listing Boosted! 🚀")
                .font(TSTheme.Font.title).foregroundColor(TSTheme.textPrimary)
            Text("Your casting call is now featured at the top for 7 days.")
                .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                .multilineTextAlignment(.center)
            Text("\(ents.producerBoostCredits) credits remaining")
                .font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
            Spacer()
            Button(lz("done")) { dismiss(); onBoostApplied?() }
                .buttonStyle(GlowButtonStyle())
        }
    }

    private var headerSection: some View {
        VStack(spacing: TSTheme.Spacing.sm) {
            ZStack {
                Circle().fill(TSTheme.accent.opacity(0.1)).frame(width: 72, height: 72)
                Image(systemName: "bolt.fill").font(.system(size: 34)).foregroundStyle(TSTheme.accentGradient)
            }
            Text("Boost: \(castingCall.title)")
                .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                .multilineTextAlignment(.center)
            Text("Featured listings get 5× more applications")
                .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                .multilineTextAlignment(.center)
        }
    }

    private var creditsBalanceSection: some View {
        HStack {
            Label("Your boost credits", systemImage: "bolt.circle")
                .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
            Spacer()
            Text("\(ents.producerBoostCredits)")
                .font(TSTheme.Font.title2).fontWeight(.bold)
                .foregroundColor(ents.producerBoostCredits > 0 ? TSTheme.accent : TSTheme.textTertiary)
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private var applyExistingSection: some View {
        Button {
            Task {
                isApplying = true
                let uid = FirebaseService.shared.currentUserID ?? "producer_1"
                let success = await EntitlementManager.shared.spendBoostCredit(
                    for: castingCall.id, producerUID: uid
                )
                isApplying = false
                if success { withAnimation { boostApplied = true } }
            }
        } label: {
            HStack(spacing: TSTheme.Spacing.sm) {
                if isApplying { ProgressView().tint(.white) }
                else {
                    Image(systemName: "bolt.fill")
                    Text("Use 1 Credit to Boost Now").fontWeight(.semibold)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 48)
        }
        .buttonStyle(GlowButtonStyle())
        .disabled(isApplying)
    }

    private var packPickerSection: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Text("Buy More Credits")
                .font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)

            ForEach(creditPacks, id: \.id) { pack in
                let selected = selectedPackID == pack.id
                Button { selectedPackID = pack.id } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(pack.label)
                                    .font(TSTheme.Font.headline)
                                    .foregroundColor(selected ? TSTheme.textPrimary : TSTheme.textSecondary)
                                if let badge = pack.badge {
                                    Text(badge)
                                        .font(.system(size: 9, weight: .black)).foregroundColor(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(TSTheme.accent).cornerRadius(TSTheme.Radius.full)
                                }
                            }
                            Text("\(pack.credits) credits · \(Int(Double(pack.credits) / 1.0)) boosts")
                                .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                        }
                        Spacer()
                        Text(pm.priceString(for: pack.id))
                            .font(TSTheme.Font.title2).fontWeight(.bold)
                            .foregroundColor(selected ? TSTheme.accent : TSTheme.textSecondary)
                        if selected {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(TSTheme.accent)
                        }
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(selected ? TSTheme.accent.opacity(0.08) : TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                        .stroke(selected ? TSTheme.accent : TSTheme.border,
                                lineWidth: selected ? 1.5 : 0.5))
                }
            }
        }
    }

    private var purchaseSection: some View {
        VStack(spacing: TSTheme.Spacing.sm) {
            Button {
                Task {
                    isPurchasing = true
                    outcome = await PurchaseManager.shared.purchase(selectedPackID)
                    isPurchasing = false
                    if outcome == .success {
                        // Auto-apply a credit if we were viewing a call
                        let uid = FirebaseService.shared.currentUserID ?? "producer_1"
                        let _ = await EntitlementManager.shared.spendBoostCredit(
                            for: castingCall.id, producerUID: uid
                        )
                        withAnimation { boostApplied = true }
                    }
                }
            } label: {
                Group {
                    if isPurchasing { ProgressView().tint(.white) }
                    else {
                        Text("Buy \(pm.priceString(for: selectedPackID)) — Get Credits")
                            .fontWeight(.semibold).frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 48)
            }
            .buttonStyle(GlowButtonStyle())
            .disabled(isPurchasing)

            Text("Credits never expire. Apply to any casting call anytime.")
                .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                .multilineTextAlignment(.center)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - 3. Talent Viewers Paywall (24h access)
// ─────────────────────────────────────────────────────────────────────────────

struct TalentViewersPaywall: View {
    @Binding var isPresented: Bool
    @Binding var showViewersList: Bool

    @StateObject private var pm   = PurchaseManager.shared
    @StateObject private var ents = EntitlementManager.shared
    @State private var isPurchasing = false
    @State private var outcome: PurchaseOutcome? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: TSTheme.Spacing.xl) {
                    Spacer()

                    // Icon
                    ZStack {
                        Circle().fill(TSTheme.accent.opacity(0.1)).frame(width: 100, height: 100)
                        Image(systemName: "eye.circle.fill")
                            .font(.system(size: 52))
                            .foregroundStyle(TSTheme.accentGradient)
                    }

                    // Headlines
                    VStack(spacing: TSTheme.Spacing.sm) {
                        Text(lz("unlock_viewers"))
                            .font(TSTheme.Font.title)
                            .foregroundColor(TSTheme.textPrimary)
                        Text("Unlock viewer identities for 24 hours")
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, TSTheme.Spacing.xl)
                    }

                    // Active window badge (if re-purchasing while still active)
                    if let remaining = ents.viewersAccessRemainingText {
                        HStack(spacing: 6) {
                            Image(systemName: "clock.fill").foregroundColor(TSTheme.success)
                            Text("Active: \(remaining)").font(TSTheme.Font.caption).foregroundColor(TSTheme.success)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(TSTheme.success.opacity(0.1))
                        .cornerRadius(TSTheme.Radius.full)
                    }

                    // Features
                    VStack(spacing: TSTheme.Spacing.md) {
                        viewersRow("See producer names & companies",  icon: "building.2.fill")
                        viewersRow("Know exactly when they viewed",   icon: "clock.fill")
                        viewersRow("Real-time new views badge",        icon: "bell.badge.fill")
                        viewersRow("Access lasts 24 hours",           icon: "timer")
                    }
                    .padding(TSTheme.Spacing.xl)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .padding(.horizontal, TSTheme.Spacing.lg)

                    // Purchase button
                    Button {
                        Task {
                            isPurchasing = true
                            outcome = await PurchaseManager.shared.purchase(TSProductID.viewersAccess)
                            isPurchasing = false
                            if outcome == .success {
                                isPresented  = false
                                showViewersList = true
                            }
                        }
                    } label: {
                        Group {
                            if isPurchasing {
                                ProgressView().tint(.white)
                            } else {
                                HStack(spacing: 8) {
                                    Image(systemName: "lock.open.fill")
                                    Text("Unlock for \(pm.priceString(for: TSProductID.viewersAccess))")
                                        .fontWeight(.semibold)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 52)
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(isPurchasing)
                    .padding(.horizontal, TSTheme.Spacing.lg)

                    // Restore
                    Button {
                        Task { await PurchaseManager.shared.restorePurchases() }
                    } label: {
                        Text("Restore Purchases")
                            .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }

                    Spacer()
                }
            }
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isPresented = false } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(TSTheme.textTertiary).font(.system(size: 20))
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .alert("Purchase Error", isPresented: Binding(
            get: { if case .failed = outcome { return true }; return false },
            set: { if !$0 { outcome = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            if case .failed(let msg) = outcome { Text(msg) }
        }
    }

    @ViewBuilder
    private func viewersRow(_ text: String, icon: String) -> some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: icon).foregroundColor(TSTheme.accent).frame(width: 20)
            Text(text).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
            Spacer()
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Boost Credit Badge (inline UI component)
// Shown on CastingCallCard to display credits balance
// ─────────────────────────────────────────────────────────────────────────────

struct BoostCreditBadge: View {
    let credits: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 10, weight: .bold))
            Text("\(credits)")
                .font(.system(size: 11, weight: .bold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(credits > 0 ? TSTheme.accent : TSTheme.surfaceSecondary)
        .cornerRadius(TSTheme.Radius.full)
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Premium Feature Gate Modifier
// Usage: .premiumGate(ent, reason: "Unlock to see full profiles") { ProducerPremiumPaywall() }
// ─────────────────────────────────────────────────────────────────────────────

struct PremiumGateModifier<Paywall: View>: ViewModifier {
    @ObservedObject var ents: EntitlementManager
    let reason: String
    let paywall: () -> Paywall
    @State private var showPaywall = false

    func body(content: Content) -> some View {
        content
            .overlay(
                Group {
                    if !ents.isProducerPremiumActive {
                        ZStack {
                            TSTheme.surfacePrimary.opacity(0.9)
                            VStack(spacing: 8) {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(TSTheme.accent)
                                Text(reason)
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                                Button("Upgrade to Pro") { showPaywall = true }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(TSTheme.accent)
                            }
                        }
                        .cornerRadius(TSTheme.Radius.md)
                    }
                }
            )
            .sheet(isPresented: $showPaywall) { paywall() }
    }
}

extension View {
    /// Convenience overload — uses EntitlementManager.shared automatically.
    @MainActor
    func premiumGate(
        reason: String = "Pro feature",
        @ViewBuilder paywall: @escaping () -> some View = { ProducerPremiumPaywall() }
    ) -> some View {
        modifier(PremiumGateModifier(ents: EntitlementManager.shared, reason: reason, paywall: paywall))
    }

    /// Full overload for injecting a custom EntitlementManager (testing / previews).
    func premiumGate(
        _ ents: EntitlementManager,
        reason: String = "Pro feature",
        @ViewBuilder paywall: @escaping () -> some View = { ProducerPremiumPaywall() }
    ) -> some View {
        modifier(PremiumGateModifier(ents: ents, reason: reason, paywall: paywall))
    }
}
