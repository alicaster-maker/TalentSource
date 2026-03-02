// ProducerAIAssistantView.swift
// TalentSource — AI Casting Assistant (Producer Pro feature)

import SwiftUI
import Combine

struct AIChatMessage: Identifiable {
    let id = UUID()
    let role: Role
    let text: String
    let results: [TalentProfile]?
    let timestamp = Date()

    enum Role { case user, assistant }
}

struct ProducerAIAssistantView: View {
    @StateObject private var payment = PaymentService.shared
    @State private var messages: [AIChatMessage] = []
    @State private var inputText = ""
    @State private var isThinking = false
    @State private var showPaywall = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                if payment.hasProducerPro {
                    chatInterface
                } else {
                    paywallView
                }
            }
            .navigationTitle(lz("ai_assistant"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showPaywall) {
            ProducerProPaywallSheet(isPresented: $showPaywall)
        }
        .onAppear {
            if messages.isEmpty && payment.hasProducerPro {
                addWelcome()
            }
        }
    }

    // ── Chat Interface ───────────────────────────────
    private var chatInterface: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: TSTheme.Spacing.md) {
                        ForEach(messages) { msg in
                            AIChatBubble(message: msg)
                                .id(msg.id)
                        }
                        if isThinking {
                            ThinkingIndicator()
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.vertical, TSTheme.Spacing.lg)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            inputBar
        }
    }

    private var inputBar: some View {
        VStack(spacing: 0) {
            Divider().background(TSTheme.border)

            // Quick suggestions if empty
            if messages.count <= 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.sm) {
                        suggestionChip("Reality adventure show, 20s, no-name talent")
                        suggestionChip("Bilingual actors, Turkish & English")
                        suggestionChip("Villain archetype, 30-40 age range")
                        suggestionChip("Visa-free, willing to travel")
                    }
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.vertical, TSTheme.Spacing.sm)
                }
                .background(TSTheme.surfacePrimary)
            }

            HStack(spacing: TSTheme.Spacing.md) {
                TextField("Describe who you're looking for...", text: $inputText, axis: .vertical)
                    .lineLimit(1...4)
                    .foregroundColor(TSTheme.textPrimary)
                    .focused($inputFocused)
                    .padding(.horizontal, TSTheme.Spacing.md)
                    .padding(.vertical, TSTheme.Spacing.sm)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)

                Button {
                    sendMessage()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(inputText.trimmingCharacters(in: .whitespaces).isEmpty
                            ? AnyShapeStyle(TSTheme.textTertiary)
                            : AnyShapeStyle(TSTheme.accentGradient))
                }
                .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || isThinking)
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.vertical, TSTheme.Spacing.md)
            .background(TSTheme.background)
        }
    }

    @ViewBuilder
    private func suggestionChip(_ text: String) -> some View {
        Button {
            inputText = text
            sendMessage()
        } label: {
            Text(text)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.accent)
                .padding(.horizontal, TSTheme.Spacing.md)
                .padding(.vertical, TSTheme.Spacing.sm)
                .background(TSTheme.accent.opacity(0.1))
                .cornerRadius(TSTheme.Radius.full)
                .lineLimit(1)
        }
    }

    // ── Paywall ──────────────────────────────────────
    private var paywallView: some View {
        VStack(spacing: TSTheme.Spacing.xl) {
            Spacer()
            ZStack {
                Circle().fill(TSTheme.accent.opacity(0.1)).frame(width: 100, height: 100)
                Image(systemName: "brain.head.profile.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(TSTheme.accentGradient)
            }
            VStack(spacing: TSTheme.Spacing.sm) {
                Text(lz("ai_assistant"))
                    .font(TSTheme.Font.title)
                    .foregroundColor(TSTheme.textPrimary)
                Text(lz("ai_desc"))
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, TSTheme.Spacing.xxl)
            }

            VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                proFeatureRow("Natural language search", icon: "text.bubble.fill")
                proFeatureRow("Filter by archetype, language, visa", icon: "line.3.horizontal.decrease.circle.fill")
                proFeatureRow("Full profile access", icon: "person.crop.circle.badge.checkmark")
                proFeatureRow("Category-based discovery", icon: "square.grid.2x2.fill")
                proFeatureRow("Unlimited shortlists", icon: "heart.fill")
            }
            .padding(TSTheme.Spacing.xl)
            .background(TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
            .padding(.horizontal, TSTheme.Spacing.lg)

            Button { showPaywall = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "crown.fill")
                    Text(lz("unlock_pro"))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlowButtonStyle())
            .padding(.horizontal, TSTheme.Spacing.lg)

            Spacer()
        }
    }

    @ViewBuilder
    private func proFeatureRow(_ text: String, icon: String) -> some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: icon).foregroundColor(TSTheme.accent).frame(width: 22)
            Text(text).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
            Spacer()
        }
    }

    // ── Logic ────────────────────────────────────────
    private func addWelcome() {
        messages.append(AIChatMessage(
            role: .assistant,
            text: "Hi! I'm your AI casting assistant. Tell me what kind of talent you're looking for — be as specific or general as you like. For example:\n\n_\"I need 3 bilingual Turkish-English women, 25-35, princess archetype, no visa issues, for a reality show.\"_",
            results: nil
        ))
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        inputText = ""
        inputFocused = false
        messages.append(AIChatMessage(role: .user, text: text, results: nil))
        isThinking = true

        // Parse query and find matching talents
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            #if DEBUG
            let results = AISearchParser.search(query: text, in: TalentProfile.mockTalents)
            #else
            let results: [TalentProfile] = []  // TODO: connect to real Firestore search
            #endif
            let reply = buildReply(for: text, results: results)
            await MainActor.run {
                isThinking = false
                messages.append(AIChatMessage(role: .assistant, text: reply, results: results.isEmpty ? nil : results))
            }
        }
    }

    private func buildReply(for query: String, results: [TalentProfile]) -> String {
        if results.isEmpty {
            return "I couldn't find exact matches for that search. Try adjusting the age range, language requirements, or archetype. You can also browse the Discover tab with filters."
        }
        return "I found **\(results.count) talent\(results.count == 1 ? "" : "s")** matching your criteria. Here are the top results:"
    }
}

// MARK: - AI Search Parser
struct AISearchParser {
    static func search(query: String, in talents: [TalentProfile]) -> [TalentProfile] {
        let q = query.lowercased()

        return talents.filter { t in
            var score = 0

            // Language match
            let langKeywords = ["turkish": "Turkish", "english": "English", "spanish": "Spanish",
                               "french": "French", "arabic": "Arabic", "german": "German"]
            for (keyword, lang) in langKeywords {
                if q.contains(keyword) && t.languages.contains(where: { $0.language.rawValue == lang }) {
                    score += 2
                }
            }

            // Age range
            let age = t.age
            if (q.contains("20s") || q.contains("twenties")) && (20...29).contains(age) { score += 2 }
            if (q.contains("30s") || q.contains("thirties")) && (30...39).contains(age) { score += 2 }
            if (q.contains("18") || q.contains("young")) && age < 25 { score += 1 }

            // Fame tier keywords
            if (q.contains("no-name") || q.contains("unknown") || q.contains("undiscovered"))
                && t.fameTier == .undiscovered { score += 2 }
            if (q.contains("rising") || q.contains("up and coming")) && t.fameTier == .rising { score += 2 }
            if q.contains("established") && t.fameTier == .established { score += 2 }

            // Persona/archetype keywords
            let archetypeMap: [(String, Archetype)] = [
                ("villain", .theVillain), ("hero", .theHero), ("underdog", .theUndertdog),
                ("love interest", .theLoveInterest), ("strategist", .theStrategist), ("strategic", .theStrategist),
                ("wild card", .theWildCard), ("wild", .theWildCard), ("peacemaker", .thePeacemaker),
                ("drama", .theDramaQueen), ("competitor", .theCompetitor), ("competitive", .theCompetitor),
                ("fan favorite", .theSweetheart), ("funny", .theComicRelief), ("comic", .theComicRelief),
                ("leader", .theLeader), ("flirt", .theFlirt), ("dark horse", .theQuietOne),
                ("overconfident", .theOverdog), ("emotional", .theEmotional), ("athletic", .thePhysical),
                ("mysterious", .theMystery)
            ]
            for (keyword, archetype) in archetypeMap {
                if q.contains(keyword) && t.archetypes.contains(archetype) { score += 3 }
            }

            // Genre keywords
            let genreMap: [(String, RealityShowGenre)] = [
                ("adventure", .adventure), ("survival", .adventure), ("dating", .dating), ("love", .dating),
                ("game show", .gameShow), ("gameshow", .gameShow), ("talent", .talentComp),
                ("cooking", .cooking), ("chef", .cooking), ("travel", .travel), ("lifestyle", .travel),
                ("business", .business), ("entrepreneur", .business), ("social", .socialExp),
                ("sports", .sports), ("athlete", .sports), ("fashion", .fashion), ("family", .family),
                ("makeover", .makeover), ("comedy", .comedy), ("nature", .nature), ("mystery", .mystery)
            ]
            for (keyword, genre) in genreMap {
                if q.contains(keyword) && t.preferredGenres.contains(genre) { score += 2 }
            }

            // Travel
            if q.contains("travel") || q.contains("seyahat") { if t.willingToTravel { score += 1 } }

            // Gender
            if q.contains("women") || q.contains("female") || q.contains("actress") {
                if t.gender == .female { score += 2 }
            }
            if q.contains("men") || q.contains("male") || q.contains("actor") {
                if t.gender == .male { score += 2 }
            }

            // Project type keywords
            if q.contains("reality") && t.preferredProjectTypes.contains(.tvSeries) { score += 1 }
            if (q.contains("film") || q.contains("cinema") || q.contains("movie")) && t.preferredProjectTypes.contains(.film) { score += 1 }

            // Skills & special abilities — search by name and category
            let skillKeywords: [(String, SkillCategory)] = [
                ("martial art", .physical), ("karate", .physical), ("judo", .physical),
                ("boxing", .physical), ("muay thai", .physical), ("wrestling", .physical),
                ("taekwondo", .physical), ("kung fu", .physical), ("mma", .physical),
                ("dance", .dancing), ("salsa", .dancing), ("ballet", .dancing), ("hip hop", .dancing),
                ("sing", .singing), ("vocal", .singing), ("cook", .culinary), ("chef", .culinary),
                ("comedy", .performance), ("improv", .performance), ("act", .acting),
                ("climb", .outdoor), ("survival", .outdoor), ("crossfit", .physical),
                ("basketball", .sports), ("football", .sports), ("soccer", .sports),
                ("swim", .sports), ("gymnastic", .physical)
            ]
            for (keyword, cat) in skillKeywords {
                if q.contains(keyword) {
                    // Match by category
                    if t.skills.contains(where: { $0.category == cat }) { score += 2 }
                    // Match by exact name (case insensitive)
                    if t.skills.contains(where: { $0.name.lowercased().contains(keyword) }) { score += 3 }
                }
            }

            // Free text skill name search
            let words = q.split(separator: " ").map(String.init)
            for word in words where word.count > 4 {
                if t.skills.contains(where: { $0.name.lowercased().contains(word) }) { score += 2 }
                if t.personalityTags.contains(where: { $0.lowercased().contains(word) }) { score += 1 }
            }

            return score > 0
        }
        .sorted { (a: TalentProfile, b: TalentProfile) in
            a.profileViews > b.profileViews
        }
        .prefix(8)
        .map { $0 as TalentProfile }
    }
}

// MARK: - Message Bubble
struct AIChatBubble: View {
    let message: AIChatMessage
    @State private var showDetail: TalentProfile? = nil

    var body: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: TSTheme.Spacing.sm) {
            HStack(alignment: .top, spacing: TSTheme.Spacing.sm) {
                if message.role == .assistant {
                    ZStack {
                        Circle().fill(TSTheme.accent.opacity(0.15)).frame(width: 32, height: 32)
                        Image(systemName: "brain.head.profile.fill")
                            .font(.system(size: 14)).foregroundColor(TSTheme.accent)
                    }
                }

                Text((try? AttributedString(markdown: message.text)) ?? AttributedString(message.text))
                    .font(TSTheme.Font.body)
                    .foregroundColor(message.role == .user ? .white : TSTheme.textPrimary)
                    .padding(.horizontal, TSTheme.Spacing.md)
                    .padding(.vertical, TSTheme.Spacing.sm)
                    .background(message.role == .user ? TSTheme.accent : TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.lg)
                    .frame(maxWidth: 280, alignment: message.role == .user ? .trailing : .leading)

                if message.role == .user { Spacer() }
            }
            .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)

            // Results cards
            if let results = message.results, !results.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.md) {
                        ForEach(results) { talent in
                            AIResultCard(talent: talent)
                                .onTapGesture { showDetail = talent }
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
        .sheet(item: $showDetail) { talent in
            TalentDetailView(talent: talent, isShortlisted: false, onToggleShortlist: {})
        }
    }
}

// MARK: - AI Result Card
struct AIResultCard: View {
    let talent: TalentProfile
    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            ZStack {
                Circle().fill(TSTheme.surfaceSecondary).frame(width: 56, height: 56)
                Image(systemName: "person.fill").font(.system(size: 24)).foregroundColor(TSTheme.textTertiary)
            }
            Text(talent.fullName)
                .font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary).lineLimit(1)
            Text(talent.fameTier.rawValue)
                .font(TSTheme.Font.micro).foregroundColor(talent.fameTier.color)
            if let country = CountryEntry.find(code: talent.countryCode) {
                Text("\(country.flag) \(country.id)")
                    .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
            }
        }
        .padding(TSTheme.Spacing.md)
        .frame(width: 120)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg).stroke(TSTheme.border, lineWidth: 0.5))
    }
}

// MARK: - Thinking Indicator
struct ThinkingIndicator: View {
    @State private var dots = 0
    let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(alignment: .top, spacing: TSTheme.Spacing.sm) {
            ZStack {
                Circle().fill(TSTheme.accent.opacity(0.15)).frame(width: 32, height: 32)
                Image(systemName: "brain.head.profile.fill").font(.system(size: 14)).foregroundColor(TSTheme.accent)
            }
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(TSTheme.textTertiary)
                        .frame(width: 7, height: 7)
                        .opacity(dots == i ? 1 : 0.3)
                }
            }
            .padding(.horizontal, TSTheme.Spacing.md).padding(.vertical, TSTheme.Spacing.sm + 4)
            .background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
            Spacer()
        }
        .onReceive(timer) { _ in dots = (dots + 1) % 3 }
    }
}

// MARK: - Producer Pro Paywall Sheet
struct ProducerProPaywallSheet: View {
    @Binding var isPresented: Bool
    @StateObject private var payment = PaymentService.shared
    @State private var purchasing = false
    @State private var selectedPlan: ProducerPlan = .monthly

    enum ProducerPlan: String, CaseIterable, Identifiable {
        case monthly = "Monthly"
        case annual  = "Annual"
        var id: String { rawValue }
        var price: String { self == .monthly ? "$9.99/mo" : "$399/yr" }
        var subtext: String { self == .monthly ? "Billed monthly" : "Save 33% · $33/mo" }
        var badge: String? { self == .annual ? "BEST VALUE" : nil }
    }

    private let freeFeatures: [(String, String)] = [
        ("Browse talent cards (names hidden)", "person.2.fill"),
        ("View 3 talent profiles/month", "eye.fill"),
        ("Post 1 casting call/month", "megaphone.fill"),
    ]
    private let proFeatures: [(String, String)] = [
        ("Unlimited talent profile access", "person.crop.circle.badge.checkmark"),
        ("Full name, contact & social links", "link"),
        ("Advanced filters (genre, persona, fitness)", "line.3.horizontal.decrease.circle.fill"),
        ("AI Casting Assistant (unlimited)", "brain.head.profile.fill"),
        ("Direct messaging with talents", "bubble.left.and.bubble.right.fill"),
        ("Unlimited shortlists & exports", "heart.fill"),
        ("Unlimited casting calls + boosting", "megaphone.fill"),
        ("Priority support", "star.fill"),
    ]

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Header
                        VStack(spacing: TSTheme.Spacing.sm) {
                            ZStack {
                                Circle().fill(TSTheme.accent.opacity(0.12)).frame(width: 90, height: 90)
                                Image(systemName: "crown.fill").font(.system(size: 40)).foregroundStyle(TSTheme.accentGradient)
                            }
                            Text(lz("producer_pro")).font(TSTheme.Font.title).foregroundColor(TSTheme.textPrimary)
                            Text(lz("cast_reality")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        }
                        .padding(.top, TSTheme.Spacing.xl)

                        // Plan selector
                        Picker("Plan", selection: $selectedPlan) {
                            ForEach(ProducerPlan.allCases) { plan in Text(plan.rawValue).tag(plan) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, TSTheme.Spacing.lg)

                        // Price card
                        VStack(spacing: 4) {
                            if let badge = selectedPlan.badge {
                                Text(badge).font(.system(size: 10, weight: .black)).foregroundColor(.white)
                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                    .background(TSTheme.success).cornerRadius(TSTheme.Radius.full)
                            }
                            Text(selectedPlan.price).font(.system(size: 36, weight: .black)).foregroundColor(TSTheme.accent)
                            Text(selectedPlan.subtext).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                        }

                        // Comparison table
                        VStack(spacing: 0) {
                            planHeader()
                            ForEach(freeFeatures, id: \.0) { feat in
                                planRow(feat.0, icon: feat.1, freeHas: true, proHas: true)
                            }
                            ForEach(proFeatures, id: \.0) { feat in
                                planRow(feat.0, icon: feat.1, freeHas: false, proHas: true)
                            }
                        }
                        .background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
                        .padding(.horizontal, TSTheme.Spacing.lg)

                        // CTA
                        VStack(spacing: TSTheme.Spacing.sm) {
                            Button {
                                purchasing = true
                                Task {
                                    let productID = selectedPlan == .annual ? TSProductID.premiumYearly : TSProductID.premiumMonthly
                                    let success = await payment.purchase(productID)
                                    purchasing = false
                                    if success { isPresented = false }
                                }
                            } label: {
                                Group {
                                    if purchasing { ProgressView().tint(.white) }
                                    else {
                                        HStack(spacing: 8) {
                                            Image(systemName: "crown.fill")
                                            Text(String(format: lz("start_plan"), selectedPlan.rawValue)).fontWeight(.semibold)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity).frame(height: 52)
                            }
                            .buttonStyle(GlowButtonStyle())

                            Button { Task { await payment.restorePurchases() } } label: {
                                Text(lz("restore_purchases")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.lg)

                        Text(lz("cancel_anytime"))
                            .font(.system(size: 11)).foregroundColor(TSTheme.textTertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, TSTheme.Spacing.xl)
                        Spacer().frame(height: 20)
                    }
                }
            }
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isPresented = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary).font(.system(size: 20))
                    }
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func planHeader() -> some View {
        HStack {
            Text(lz("feature_btn")).font(.system(size: 11, weight: .bold)).foregroundColor(TSTheme.textTertiary).textCase(.uppercase).tracking(0.5)
            Spacer()
            Text(lz("free_label")).font(.system(size: 11, weight: .bold)).foregroundColor(TSTheme.textTertiary).frame(width: 44)
            Text("Pro").font(.system(size: 11, weight: .bold)).foregroundColor(TSTheme.accent).frame(width: 44)
        }
        .padding(.horizontal, TSTheme.Spacing.lg).padding(.vertical, 10)
        .background(TSTheme.surfaceSecondary)
        Divider().background(TSTheme.border)
    }

    @ViewBuilder
    private func planRow(_ text: String, icon: String, freeHas: Bool, proHas: Bool) -> some View {
        HStack(spacing: TSTheme.Spacing.sm) {
            Image(systemName: icon).font(.system(size: 12)).foregroundColor(TSTheme.accent).frame(width: 18)
            Text(text).font(.system(size: 13)).foregroundColor(TSTheme.textPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Image(systemName: freeHas ? "checkmark" : "xmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(freeHas ? TSTheme.success : TSTheme.textTertiary.opacity(0.3))
                .frame(width: 44)
            Image(systemName: proHas ? "checkmark" : "xmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(proHas ? TSTheme.success : TSTheme.textTertiary.opacity(0.3))
                .frame(width: 44)
        }
        .padding(.horizontal, TSTheme.Spacing.lg).padding(.vertical, 10)
        Divider().background(TSTheme.border.opacity(0.5)).padding(.leading, TSTheme.Spacing.lg)
    }
}
