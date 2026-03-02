// CastingCallsView.swift
// TalentSource — Casting Calls Feed + Create Listing

import SwiftUI
import Combine
import FirebaseFirestore

// MARK: - ViewModel
@MainActor
final class CastingCallsViewModel: ObservableObject {
    @Published var calls: [CastingCall] = []
    @Published var showCreateSheet = false
    @Published var showBoostSheet: CastingCall? = nil
    @Published var selectedCall: CastingCall? = nil
    @Published var filterType: RealityShowGenre? = nil
    @Published var searchText: String = ""
    @Published var isLoading: Bool = false

    private var listener: ListenerRegistration?
    /// Cache: producerID -> (name, company)
    private var producerCache: [String: (name: String, company: String)] = [:]

    private var signOutObserver: Any?

    init() {
        startListener()
        signOutObserver = NotificationCenter.default.addObserver(
            forName: .tsSignOut, object: nil, queue: .main
        ) { [weak self] _ in
            self?.listener?.remove()
            self?.listener = nil
            self?.calls = []
            self?.producerCache = [:]
        }
    }

    deinit {
        listener?.remove()
        if let obs = signOutObserver { NotificationCenter.default.removeObserver(obs) }
    }

    // MARK: - Firestore Listener

    func startListener() {
        listener?.remove()
        let db = Firestore.firestore()
        listener = db.collection("castingCalls")
            .order(by: "createdAt", descending: true)
            .addSnapshotListener { [weak self] snap, error in
                guard let self else { return }
                if let error {
                    print("⚠️ [CastingCalls] Listener error: \(error.localizedDescription)")
                    return
                }
                guard let snap else { return }
                var decoded = snap.documents.compactMap { doc -> CastingCall? in
                    var data = doc.data()
                    for key in ["createdAt", "deadline", "boostExpiresAt"] {
                        if let ts = data[key] as? Timestamp {
                            data[key] = ts.dateValue().timeIntervalSince1970
                        }
                    }
                    guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                          var call = try? JSONDecoder().decode(CastingCall.self, from: jsonData) else {
                        print("⚠️ [CastingCalls] Decode failed for: \(doc.documentID)")
                        return nil
                    }
                    call.id = doc.documentID
                    return call
                }
                // Süresi dolmuş ilanları client-side filtrele
                .filter { !$0.isExpired }

                // Fetch missing producer names before publishing to UI
                let uniqueIDs = Set(decoded.map(\.producerID)).filter { !$0.isEmpty }
                let uncachedIDs = uniqueIDs.filter { self.producerCache[$0] == nil }

                if uncachedIDs.isEmpty {
                    // All cached — overlay and publish immediately
                    for i in decoded.indices {
                        if let cached = self.producerCache[decoded[i].producerID] {
                            decoded[i].producerName = cached.name
                            decoded[i].producerCompany = cached.company
                        }
                    }
                    self.calls = decoded
                    print("✅ [CastingCalls] Loaded \(decoded.count) active calls (all cached)")
                } else {
                    // Fetch first, then overlay and publish
                    Task {
                        await self.refreshProducerInfo(for: uncachedIDs)
                        for i in decoded.indices {
                            if let cached = self.producerCache[decoded[i].producerID] {
                                decoded[i].producerName = cached.name
                                decoded[i].producerCompany = cached.company
                            }
                        }
                        self.calls = decoded
                        print("✅ [CastingCalls] Loaded \(decoded.count) active calls (fetched \(uncachedIDs.count) producers)")
                    }
                }
            }
    }

    /// Fetch latest producer names/companies and update calls in-place
    private func refreshProducerInfo(for producerIDs: Set<String>) async {
        let db = Firestore.firestore()
        var changed = false
        for pid in producerIDs {
            guard producerCache[pid] == nil else { continue }
            guard let doc = try? await db.collection("producers").document(pid).getDocument(),
                  doc.exists, let data = doc.data() else { continue }
            let name = data["fullName"] as? String ?? data["name"] as? String ?? ""
            let company = data["company"] as? String ?? ""
            guard !name.isEmpty else { continue }
            producerCache[pid] = (name: name, company: company)
            changed = true
        }
        guard changed else { return }
        // Re-apply cache to current calls
        for i in calls.indices {
            if let cached = producerCache[calls[i].producerID] {
                calls[i].producerName = cached.name
                calls[i].producerCompany = cached.company
            }
        }
    }

    var filtered: [CastingCall] {
        let base = calls.filter { !$0.isExpired }

        // Genre filtresi
        let typed = filterType == nil ? base : base.filter { $0.realityGenre == filterType }

        // Metin araması — proje adı, başlık, şirket
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let searched: [CastingCall]
        if q.isEmpty {
            searched = typed
        } else {
            searched = typed.filter { call in
                call.title.lowercased().contains(q)
                || call.projectTitle.lowercased().contains(q)
                || call.showTitle.lowercased().contains(q)
                || call.producerCompany.lowercased().contains(q)
                || call.realityGenre.rawValue.lowercased().contains(q)
                || call.description.lowercased().contains(q)
            }
        }

        // Boosted öne al
        return searched.sorted { a, b in
            if a.isBoostActive && !b.isBoostActive { return true }
            if !a.isBoostActive && b.isBoostActive { return false }
            return a.createdAt > b.createdAt
        }
    }

    var isSearching: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    func post(call: CastingCall) {
        var c = call
        c.id = UUID().uuidString
        c.createdAt = Date()
        // Mevcut producer bilgilerini ekle
        c.producerID = FirebaseService.shared.currentUserID ?? ""

        Task {
            await saveToFirestore(c)
            // Notify talents
            NotificationService.shared.sendCastingCallNotification(
                call: c,
                forGenres: Set(RealityShowGenre.allCases)
            )
        }
    }

    func update(call: CastingCall) {
        // Optimistic local update so detail/card views reflect changes immediately
        if let idx = calls.firstIndex(where: { $0.id == call.id }) {
            calls[idx] = call
        }
        Task { await saveToFirestore(call) }
    }

    func delete(call: CastingCall) {
        Task {
            let db = Firestore.firestore()
            try? await db.collection("castingCalls").document(call.id).delete()
            print("🗑️ [Firestore] Casting call deleted: \(call.id)")
        }
    }

    // MARK: - Firestore Write

    private func saveToFirestore(_ call: CastingCall) async {
        let db = Firestore.firestore()
        guard let jsonData = try? JSONEncoder().encode(call),
              var dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return }

        // epoch → Timestamp
        for key in ["createdAt", "deadline", "boostExpiresAt"] {
            if let epoch = dict[key] as? TimeInterval {
                dict[key] = Timestamp(date: Date(timeIntervalSince1970: epoch))
            }
        }
        try? await db.collection("castingCalls").document(call.id).setData(dict, merge: true)
        print("✅ [Firestore] Casting call saved: \(call.id)")
    }

    /// Apply an existing boost credit to a call.
    /// Returns false if no credits. Caller handles purchase flow if needed.
    func applyBoostCredit(to call: CastingCall) async -> Bool {
        let uid = FirebaseService.shared.currentUserID ?? "producer_1"
        let spent = await EntitlementManager.shared.spendBoostCredit(
            for: call.id, producerUID: uid
        )
        guard spent else { return false }
        if let idx = calls.firstIndex(where: { $0.id == call.id }) {
            calls[idx].isBoosted     = true
            calls[idx].boostExpiresAt = Calendar.current.date(byAdding: .day, value: 7, to: Date())
        }
        return true
    }

    /// Legacy shim — kept so BoostPaymentSheet compiles
    func boost(_ call: CastingCall, plan: BoostPlan) async -> Bool {
        return await applyBoostCredit(to: call)
    }
}

// MARK: - Main View
struct CastingCallsView: View {
    @StateObject private var vm = CastingCallsViewModel()
    @StateObject private var payment = PaymentService.shared
    @EnvironmentObject var authVM: AuthViewModel
    @State private var showCreateSheet = false
    @State private var showBoost: CastingCall? = nil
    @State private var showDetail: CastingCall? = nil
    @State private var selectedTab: CastingTab = .all
    @State private var showPaywall = false

    enum CastingTab { case all, myPosts }

    var isProducer: Bool { authVM.currentUserType == .producer }
    var producerID: String { FirebaseService.shared.currentUserID ?? "" }

    // My own posts — producer only
    var myPosts: [CastingCall] {
        vm.calls.filter { $0.producerID == producerID }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    // ── Tab selector (My Posts tab only visible for producers) ──
                    if isProducer {
                        castingTabPicker
                    }

                    if selectedTab == .all {
                        // ── Search Bar ───────────────────
                        searchBar
                        // ── Genre Filter Chips ───────────
                        filterBar
                        if vm.filtered.isEmpty {
                            emptyState
                        } else {
                            ScrollView {
                                LazyVStack(spacing: TSTheme.Spacing.md) {
                                    ForEach(vm.filtered) { call in
                                        CastingCallCard(call: call, isProducer: isProducer) {
                                            showBoost = call
                                        }
                                        .onTapGesture { showDetail = call }
                                    }
                                }
                                .padding(TSTheme.Spacing.lg)
                            }
                        }
                    } else {
                        myPostsTab
                    }
                }
            }
            .navigationTitle(lz("casting_calls"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isProducer {
                        let credits = EntitlementManager.shared.producerBoostCredits
                        BoostCreditBadge(credits: credits)
                    }
                }
            }
            .toolbar {
                if isProducer {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            #if DEBUG
                            showCreateSheet = true
                            #else
                            if payment.hasProducerPro {
                                showCreateSheet = true
                            } else {
                                showPaywall = true
                            }
                            #endif
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                Text(lz("post"))
                            }
                            .foregroundColor(TSTheme.accent)
                            .font(TSTheme.Font.callout)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateCastingCallSheet(vm: vm)
        }
        .sheet(isPresented: $showPaywall) {
            ProducerPremiumPaywall()
        }
        .sheet(item: $showBoost) { call in
            BoostCreditsPaywall(castingCall: call) {
                showBoost = nil
            }
        }
        .sheet(item: $showDetail) { call in
            CastingCallDetailView(call: call, isProducer: isProducer, vm: vm)
        }
    }

    // ── Tab Picker ────────────────────────────────────────────────────────────

    private var castingTabPicker: some View {
        HStack(spacing: 0) {
            tabButton(title: lz("all_calls"), tab: .all)
            tabButton(title: lz("my_posts"), tab: .myPosts, badge: myPosts.isEmpty ? nil : myPosts.count)
        }
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.vertical, TSTheme.Spacing.sm)
        .background(TSTheme.background)
    }

    private func tabButton(title: String, tab: CastingTab, badge: Int? = nil) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { selectedTab = tab } } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(selectedTab == tab ? TSTheme.Font.captionBold : TSTheme.Font.caption)
                    .foregroundColor(selectedTab == tab ? TSTheme.accent : TSTheme.textTertiary)
                if let b = badge {
                    Text("\(b)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(TSTheme.accent)
                        .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                selectedTab == tab
                    ? TSTheme.accent.opacity(0.1)
                    : Color.clear
            )
            .cornerRadius(TSTheme.Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                    .stroke(selectedTab == tab ? TSTheme.accent.opacity(0.3) : Color.clear, lineWidth: 1)
            )
        }
    }

    // ── My Posts Tab Content ──────────────────────────────────────────────────

    private var myPostsTab: some View {
        Group {
            if myPosts.isEmpty {
                VStack(spacing: TSTheme.Spacing.lg) {
                    Spacer()
                    Image(systemName: "megaphone")
                        .font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                    Text(lz("no_my_posts"))
                        .font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                    Text(lz("no_my_posts_desc"))
                        .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                        .multilineTextAlignment(.center).padding(.horizontal, 40)
                    #if DEBUG
                    Button { showCreateSheet = true } label: {
                        Label(lz("post_casting"), systemImage: "plus")
                            .font(TSTheme.Font.body.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 24).padding(.vertical, 12)
                            .background(TSTheme.accent)
                            .clipShape(Capsule())
                    }
                    #else
                    if payment.hasProducerPro {
                        Button { showCreateSheet = true } label: {
                            Label(lz("post_casting"), systemImage: "plus")
                                .font(TSTheme.Font.body.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 24).padding(.vertical, 12)
                                .background(TSTheme.accent)
                                .clipShape(Capsule())
                        }
                    }
                    #endif
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: TSTheme.Spacing.md) {
                        ForEach(myPosts) { call in
                            MyPostCard(call: call, vm: vm)
                        }
                    }
                    .padding(TSTheme.Spacing.lg)
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: TSTheme.Spacing.sm) {
            HStack(spacing: TSTheme.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(vm.searchText.isEmpty ? TSTheme.textTertiary : TSTheme.accent)
                    .font(.system(size: 15))
                TextField("Search by title, show name, genre…", text: $vm.searchText)
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textPrimary)
                    .autocorrectionDisabled()
                if !vm.searchText.isEmpty {
                    Button {
                        withAnimation { vm.searchText = "" }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(TSTheme.textTertiary)
                            .font(.system(size: 15))
                    }
                }
            }
            .padding(.horizontal, TSTheme.Spacing.md)
            .padding(.vertical, 10)
            .background(TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                    .stroke(vm.searchText.isEmpty ? TSTheme.border : TSTheme.accent.opacity(0.5), lineWidth: 1)
            )
        }
        .padding(.horizontal, TSTheme.Spacing.lg)
        .padding(.top, TSTheme.Spacing.sm)
        .padding(.bottom, TSTheme.Spacing.xs)
        .background(TSTheme.background)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: TSTheme.Spacing.sm) {
                // "All" chip
                Button { withAnimation { vm.filterType = nil } } label: {
                    Text(lz("all"))
                        .font(TSTheme.Font.caption)
                        .foregroundColor(vm.filterType == nil ? .white : TSTheme.textSecondary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(vm.filterType == nil ? TSTheme.accent : TSTheme.surfaceSecondary)
                        .cornerRadius(TSTheme.Radius.full)
                }
                ForEach(RealityShowGenre.allCases) { genre in
                    filterChip(genre)
                }
            }
            .padding(.horizontal, TSTheme.Spacing.lg)
            .padding(.vertical, TSTheme.Spacing.sm)
        }
        .background(TSTheme.surfacePrimary)
    }

    @ViewBuilder
    private func filterChip(_ genre: RealityShowGenre) -> some View {
        let isSelected = vm.filterType == genre
        Button { withAnimation { vm.filterType = vm.filterType == genre ? nil : genre } } label: {
            HStack(spacing: 4) {
                Image(systemName: genre.icon).font(.system(size: 10))
                Text(genre.shortName).font(TSTheme.Font.caption)
            }
            .foregroundColor(isSelected ? .white : TSTheme.textSecondary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(isSelected ? genre.color : TSTheme.surfaceSecondary)
            .cornerRadius(TSTheme.Radius.full)
        }
    }

    private var emptyState: some View {
        VStack(spacing: TSTheme.Spacing.lg) {
            Spacer()
            if vm.isSearching {
                Image(systemName: "magnifyingglass").font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                Text("No results for \"\(vm.searchText)\"")
                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                Text(lz("try_search"))
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                Button {
                    withAnimation { vm.searchText = ""; vm.filterType = nil }
                } label: {
                    Text(lz("clear_search"))
                        .font(TSTheme.Font.callout)
                        .foregroundColor(TSTheme.accent)
                }
            } else {
                Image(systemName: "megaphone.fill").font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                Text(lz("no_casting")).font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                if isProducer { Text(lz("post_casting")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary) }
            }
            Spacer()
        }
    }
}

// MARK: - Casting Call Card
struct CastingCallCard: View {
    let call: CastingCall
    let isProducer: Bool
    let onBoost: () -> Void
    @StateObject private var appService = ApplicationService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if call.isBoostActive {
                            HStack(spacing: 3) {
                                Image(systemName: "bolt.fill").font(.system(size: 9))
                                Text(lz("featured")).font(TSTheme.Font.micro)
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(TSTheme.accent)
                            .cornerRadius(TSTheme.Radius.full)
                        }
                        Text(call.realityGenre.shortName)
                            .font(TSTheme.Font.micro)
                            .foregroundColor(call.realityGenre.color)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(call.realityGenre.color.opacity(0.15))
                            .cornerRadius(TSTheme.Radius.full)
                    }
                    Text(call.showTitle.isEmpty ? call.title : call.showTitle)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    HStack(spacing: 4) {
                        if call.castingType == .openCall {
                            Text(lz("open_call")).font(.system(size: 9, weight: .black)).foregroundColor(.white)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(TSTheme.warning).cornerRadius(TSTheme.Radius.full)
                        }
                        Text(call.projectTitle.isEmpty ? call.producerCompany : call.projectTitle)
                            .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(call.producerName).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                    Text(timeAgo(call.createdAt)).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                }
            }

            if !call.description.isEmpty {
                Text(call.description)
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textSecondary)
                    .lineLimit(2)
            }

            HStack(spacing: TSTheme.Spacing.sm) {
                // Show type badge
                if call.castingType == .openCall {
                    tag("\(call.totalRolesCount) roles", icon: "person.3.fill")
                    if call.maleCount > 0 { tag("\(call.maleCount)M", icon: "person.fill") }
                    if call.femaleCount > 0 { tag("\(call.femaleCount)F", icon: "person.fill") }
                } else {
                    if call.ageMin > 0 || call.ageMax < 99 {
                        tag("\(call.ageMin)–\(call.ageMax) yrs", icon: "person.fill")
                    }
                    if call.genderPreference != "Any" {
                        tag(call.genderPreference, icon: "figure.stand")
                    }
                }
                if !call.location.isEmpty {
                    tag(call.location, icon: "mappin.fill")
                }
                Spacer()

                // Boost button for producer's own calls
                if isProducer && !call.isBoostActive {
                    Button {
                        onBoost()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "bolt.fill").font(.system(size: 10))
                            Text(lz("boost")).font(TSTheme.Font.micro)
                        }
                        .foregroundColor(TSTheme.accent)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(TSTheme.accent.opacity(0.1))
                        .cornerRadius(TSTheme.Radius.full)
                    }
                }
            }

            HStack {
                Label("Deadline: \(formatted(call.deadline))", systemImage: "calendar")
                    .font(TSTheme.Font.micro)
                    .foregroundColor(isDeadlineSoon(call.deadline) ? TSTheme.warning : TSTheme.textTertiary)
                Spacer()
                if isProducer {
                    let count = appService.applications(for: call.id).count
                    HStack(spacing: 4) {
                        Image(systemName: "person.3.fill").font(.system(size: 10))
                        Text(count == 0 ? lz("apply_arrow") : "\(count)").font(TSTheme.Font.caption)
                    }.foregroundColor(count > 0 ? TSTheme.accent : TSTheme.textTertiary)
                } else {
                    let applied = appService.hasApplied(talentID: FirebaseService.shared.currentUserID ?? "", callID: call.id)
                    if applied {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 10))
                            Text(lz("already_applied")).font(TSTheme.Font.micro)
                        }.foregroundColor(TSTheme.success)
                    } else {
                        Text(lz("apply_arrow")).font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                    }
                }
            }
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(
            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(call.isBoostActive ? TSTheme.accent.opacity(0.4) : TSTheme.border, lineWidth: call.isBoostActive ? 1 : 0.5)
        )
        .shadow(color: call.isBoostActive ? TSTheme.accent.opacity(0.1) : .clear, radius: 8)
    }

    @ViewBuilder
    private func tag(_ text: String, icon: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 9))
            Text(text).font(TSTheme.Font.micro)
        }
        .foregroundColor(TSTheme.textTertiary)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(TSTheme.surfaceSecondary)
        .cornerRadius(TSTheme.Radius.full)
    }

    private func timeAgo(_ date: Date) -> String {
        let diff = Date().timeIntervalSince(date)
        if diff < 3600 { return "\(Int(diff/60))m ago" }
        if diff < 86400 { return "\(Int(diff/3600))h ago" }
        return "\(Int(diff/86400))d ago"
    }
    private func formatted(_ date: Date) -> String {
        let f = DateFormatter(); f.dateStyle = .medium; return f.string(from: date)
    }
    private func isDeadlineSoon(_ date: Date) -> Bool {
        Date().distance(to: date) < 86400 * 5
    }
}

// MARK: - Casting Call Detail
struct CastingCallDetailView: View {
    let call: CastingCall
    let isProducer: Bool
    @ObservedObject var vm: CastingCallsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showApplySheet = false
    @State private var showApplicationsList = false
    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var producerProfile: ProducerProfile? = nil
    @State private var showProducerProfile = false
    @State private var toastMessage: String? = nil
    @StateObject private var appService = ApplicationService.shared
    @EnvironmentObject var authVM: AuthViewModel

    /// Explicitly tracked live call — updated via onReceive to work reliably in sheets
    @State private var liveCall: CastingCall

    init(call: CastingCall, isProducer: Bool, vm: CastingCallsViewModel) {
        self.call = call
        self.isProducer = isProducer
        self.vm = vm
        _liveCall = State(initialValue: call)
    }

    var talentID: String { authVM.currentUserID ?? "" }
    var hasApplied: Bool { appService.hasApplied(talentID: talentID, callID: call.id) }
    var applicationCount: Int { appService.applications(for: call.id).count }
    var isOwnPost: Bool { call.producerID == (FirebaseService.shared.currentUserID ?? "") }

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {
                        // ── Header: Title + Badges ──────────────────
                        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                            HStack {
                                Text(liveCall.realityGenre.localizedName)
                                    .font(TSTheme.Font.micro).foregroundColor(TSTheme.accent)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(TSTheme.accent.opacity(0.1)).cornerRadius(TSTheme.Radius.full)
                                if liveCall.castingType == .openCall {
                                    Text(lz("open_call"))
                                        .font(.system(size: 9, weight: .black)).foregroundColor(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 3)
                                        .background(TSTheme.warning).cornerRadius(TSTheme.Radius.full)
                                }
                                if liveCall.isBoostActive {
                                    HStack(spacing: 3) {
                                        Image(systemName: "bolt.fill").font(.system(size: 9))
                                        Text(lz("featured")).font(TSTheme.Font.micro)
                                    }.foregroundColor(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(TSTheme.accent).cornerRadius(TSTheme.Radius.full)
                                }
                                Spacer()
                            }
                            Text(liveCall.title)
                                .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                        }

                        // ── Project Info Card ──────────────────────
                        VStack(spacing: 0) {
                            if !liveCall.showTitle.isEmpty {
                                infoRow(icon: "tv", label: lz("detail_show_name"), value: liveCall.showTitle)
                                Divider().padding(.leading, 44)
                            }
                            if !liveCall.projectTitle.isEmpty {
                                infoRow(icon: "folder", label: lz("detail_project_name"), value: liveCall.projectTitle)
                                Divider().padding(.leading, 44)
                            }
                            if liveCall.castingType == .singleRole {
                                infoRow(icon: "person.fill.questionmark", label: lz("detail_role_sought"), value: liveCall.title)
                                Divider().padding(.leading, 44)
                            }
                            // Producer
                            HStack(spacing: TSTheme.Spacing.md) {
                                Image(systemName: "person.crop.square")
                                    .font(.system(size: 16))
                                    .foregroundColor(TSTheme.accent)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lz("detail_posted_by"))
                                        .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                    Button {
                                        Task {
                                            producerProfile = await FirebaseService.shared.fetchProducerProfile(uid: liveCall.producerID)
                                            if producerProfile != nil { showProducerProfile = true }
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(liveCall.producerName.isEmpty ? liveCall.producerCompany : "\(liveCall.producerName) · \(liveCall.producerCompany)")
                                                .font(TSTheme.Font.body)
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 9, weight: .semibold))
                                        }
                                        .foregroundColor(TSTheme.accent)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, TSTheme.Spacing.md)
                            .padding(.vertical, TSTheme.Spacing.sm)
                        }
                        .background(TSTheme.surfacePrimary)
                        .cornerRadius(TSTheme.Radius.lg)
                        .overlay(
                            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                .stroke(TSTheme.border, lineWidth: 0.5)
                        )

                        // ── Description ────────────────────────────
                        if !liveCall.description.isEmpty {
                            section(lz("detail_about_show")) { Text(liveCall.description).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary) }
                        }

                        if !liveCall.characterDescription.isEmpty {
                            section(lz("detail_character_notes")) { Text(liveCall.characterDescription).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary) }
                        }

                        // Open-call: show all roles
                        if liveCall.castingType == .openCall && !liveCall.roles.isEmpty {
                            section("Roles We're Casting") {
                                VStack(spacing: TSTheme.Spacing.sm) {
                                    // Summary row
                                    HStack(spacing: TSTheme.Spacing.lg) {
                                        VStack {
                                            Text("\(liveCall.totalRolesCount)").font(.system(size: 28, weight: .black)).foregroundColor(TSTheme.accent)
                                            Text(lz("total")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                        }
                                        if liveCall.maleCount > 0 {
                                            VStack {
                                                Text("\(liveCall.maleCount)").font(.system(size: 28, weight: .black)).foregroundColor(.blue)
                                                Text(lz("male")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                            }
                                        }
                                        if liveCall.femaleCount > 0 {
                                            VStack {
                                                Text("\(liveCall.femaleCount)").font(.system(size: 28, weight: .black)).foregroundColor(.pink)
                                                Text(lz("female")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                            }
                                        }
                                        if liveCall.anyGenderCount > 0 {
                                            VStack {
                                                Text("\(liveCall.anyGenderCount)").font(.system(size: 28, weight: .black)).foregroundColor(TSTheme.textSecondary)
                                                Text(lz("any")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                            }
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(TSTheme.Spacing.md)
                                    .background(TSTheme.accent.opacity(0.05))
                                    .cornerRadius(TSTheme.Radius.md)

                                    ForEach(liveCall.roles) { role in
                                        HStack(spacing: TSTheme.Spacing.md) {
                                            ZStack {
                                                Circle().fill(role.persona.color.opacity(0.15)).frame(width: 36, height: 36)
                                                Image(systemName: role.persona.icon).font(.system(size: 14)).foregroundColor(role.persona.color)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(role.roleName.isEmpty ? role.persona.rawValue : role.roleName)
                                                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                                Text("\(role.genderPreference) · \(role.ageMin)–\(role.ageMax) yrs")
                                                    .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                                if !role.notes.isEmpty {
                                                    Text(role.notes).font(TSTheme.Font.micro).foregroundColor(TSTheme.textSecondary)
                                                }
                                            }
                                            Spacer()
                                            Text("×\(role.count)").font(.system(size: 16, weight: .bold)).foregroundColor(TSTheme.accent)
                                        }
                                        .padding(TSTheme.Spacing.md)
                                        .background(TSTheme.surfacePrimary)
                                        .cornerRadius(TSTheme.Radius.md)
                                    }
                                }
                            }
                        }

                        section("Requirements") {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                if liveCall.castingType == .singleRole {
                                    reqRow("Age", "\(liveCall.ageMin)–\(liveCall.ageMax) years")
                                    reqRow("Gender", liveCall.genderPreference)
                                }
                                if !liveCall.requiredLanguages.isEmpty {
                                    reqRow("Languages", liveCall.requiredLanguages.joined(separator: ", "))
                                } else if !liveCall.languages.isEmpty {
                                    reqRow("Languages", liveCall.languages.joined(separator: ", "))
                                }
                                if !liveCall.filmingLocation.isEmpty { reqRow("Location", liveCall.filmingLocation) }
                                else if !liveCall.location.isEmpty { reqRow("Location", liveCall.location) }
                                if !liveCall.filmingDates.isEmpty { reqRow("Filming Dates", liveCall.filmingDates) }
                                reqRow("Deadline", {
                                    let f = DateFormatter(); f.dateStyle = .long; return f.string(from: liveCall.deadline)
                                }())
                            }
                        }

                        if isProducer {
                            // Producer: see applications
                            Button { showApplicationsList = true } label: {
                                HStack {
                                    Image(systemName: "person.3.fill")
                                    Text(applicationCount == 0 ? lz("no_applications_yet") : String(format: lz("view_applications_count"), applicationCount))
                                }
                                .frame(maxWidth: .infinity)
                            }.buttonStyle(GlowButtonStyle())
                        } else {
                            // Talent: apply / withdraw
                            if hasApplied {
                                VStack(spacing: TSTheme.Spacing.sm) {
                                    HStack(spacing: 8) {
                                        Image(systemName: "checkmark.circle.fill").foregroundColor(TSTheme.success)
                                        Text(lz("already_applied")).font(TSTheme.Font.headline).foregroundColor(TSTheme.success)
                                    }
                                    Button {
                                        withAnimation {
                                            appService.withdraw(talentID: talentID, callID: call.id)
                                        }
                                    } label: {
                                        Text(lz("withdraw_application")).frame(maxWidth: .infinity)
                                    }.buttonStyle(DangerButtonStyle())
                                }
                            } else {
                                Button { showApplySheet = true } label: {
                                    Text(lz("apply_now")).frame(maxWidth: .infinity)
                                }.buttonStyle(GlowButtonStyle())
                            }
                        }

                        Spacer().frame(height: 40)
                    }
                    .padding(TSTheme.Spacing.xl)
                }
            }
            .navigationTitle(liveCall.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isProducer && isOwnPost {
                        HStack(spacing: 12) {
                            Button { showEdit = true } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "pencil")
                                    Text(lz("edit"))
                                }
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(TSTheme.accent)
                            }
                            Button { showDeleteConfirm = true } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(TSTheme.danger)
                            }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary) }
                }
            }
            .alert(lz("delete_casting_call"), isPresented: $showDeleteConfirm) {
                Button(lz("delete"), role: .destructive) {
                    vm.delete(call: liveCall)
                    dismiss()
                }
                Button(lz("cancel"), role: .cancel) {}
            } message: {
                Text(lz("delete_casting_confirm"))
            }
        }
        .sheet(isPresented: $showApplySheet) {
            ApplySheet(call: liveCall)
        }
        .sheet(isPresented: $showApplicationsList) {
            ProducerApplicationsView(call: liveCall, castingVM: vm)
                .environmentObject(authVM)
        }
        .sheet(isPresented: $showEdit) {
            EditCastingCallSheet(call: liveCall, vm: vm)
        }
        .sheet(isPresented: $showProducerProfile) {
            if let profile = producerProfile {
                ProducerPublicProfileView(
                    producer: profile,
                    showMessageButton: !isProducer,
                    onMessageSent: { name in
                        toastMessage = String(format: lz("message_sent_toast"), name)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                            withAnimation(.easeOut(duration: 0.3)) { toastMessage = nil }
                        }
                    }
                )
                .environmentObject(authVM)
            }
        }
        .overlay(alignment: .top) {
            if let toast = toastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.white)
                    Text(toast)
                        .font(TSTheme.Font.callout)
                        .foregroundColor(.white)
                }
                .padding(.horizontal, TSTheme.Spacing.lg)
                .padding(.vertical, TSTheme.Spacing.md)
                .background(TSTheme.success)
                .cornerRadius(TSTheme.Radius.lg)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: toastMessage)
            }
        }
        .task {
            if isProducer && isOwnPost {
                let pid = FirebaseService.shared.currentUserID ?? ""
                appService.startProducerListener(callID: call.id, producerID: pid)
            }
        }
        .onReceive(vm.$calls) { updatedCalls in
            if let updated = updatedCalls.first(where: { $0.id == call.id }) {
                liveCall = updated
            }
        }
    }

    @ViewBuilder
    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Text(title.uppercased()).sectionHeader()
            content()
        }
    }

    @ViewBuilder
    private func reqRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
            Spacer()
            Text(value).font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
        }
    }

    @ViewBuilder
    private func infoRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(TSTheme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                Text(value)
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
            }
            Spacer()
        }
        .padding(.horizontal, TSTheme.Spacing.md)
        .padding(.vertical, TSTheme.Spacing.sm)
    }
}

// MARK: - Apply Sheet
struct ApplySheet: View {
    let call: CastingCall
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authVM: AuthViewModel
    @StateObject private var appService = ApplicationService.shared
    @State private var coverLetter = ""
    @State private var answers: [QuestionnaireAnswer] = []
    @State private var submitted = false
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                if submitted {
                    VStack(spacing: TSTheme.Spacing.md) {
                        Spacer()
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundColor(TSTheme.success)
                        Text(lz("application_sent")).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                        Text(lz("app_sent_desc"))
                            .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).multilineTextAlignment(.center)
                        Spacer()
                        Button(lz("done")) { dismiss() }.buttonStyle(GlowButtonStyle()).padding(.horizontal, TSTheme.Spacing.xl)
                        Spacer().frame(height: 20)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: TSTheme.Spacing.xl) {
                            // Header
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("applying_for")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                                Text(call.title).font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                                Text(call.producerName).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, TSTheme.Spacing.xl).padding(.top, TSTheme.Spacing.xl)

                            // Cover note
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("cover_note")).sectionHeader()
                                TextEditor(text: $coverLetter)
                                    .foregroundColor(TSTheme.textPrimary)
                                    .frame(height: 140)
                                    .padding(TSTheme.Spacing.md)
                                    .background(TSTheme.surfacePrimary)
                                    .cornerRadius(TSTheme.Radius.md)
                            }.padding(.horizontal, TSTheme.Spacing.xl)

                            // Questionnaire
                            if !call.questions.isEmpty {
                                VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
                                    Label("Producer Questions", systemImage: "questionmark.circle.fill")
                                        .font(TSTheme.Font.callout)
                                        .fontWeight(.semibold)
                                        .foregroundColor(TSTheme.textPrimary)

                                    ForEach(call.questions.indices, id: \.self) { idx in
                                        questionField(for: idx)
                                    }
                                }.padding(.horizontal, TSTheme.Spacing.xl)
                            }

                            Text(lz("profile_shared_note"))
                                .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                .padding(.horizontal, TSTheme.Spacing.xl)

                            // Submit
                            Button {
                                isLoading = true
                                let talentID = FirebaseService.shared.currentUserID ?? ""
                                let talentName = ProfileStore.shared.talentProfile.fullName
                                Task {
                                    await appService.apply(
                                        call: call,
                                        talentID: talentID,
                                        talentName: talentName,
                                        talentPhotoURL: ProfileStore.shared.talentProfile.profilePhotoURL,
                                        coverNote: coverLetter,
                                        questionnaireAnswers: answers.filter { !$0.answer.isEmpty }
                                    )
                                    withAnimation { submitted = true }
                                    isLoading = false
                                }
                            } label: {
                                HStack {
                                    if isLoading { ProgressView().tint(.white) }
                                    else { Text(lz("send_application")).frame(maxWidth: .infinity) }
                                }
                            }
                            .buttonStyle(GlowButtonStyle())
                            .padding(.horizontal, TSTheme.Spacing.xl)
                            .disabled(hasUnansweredRequired)

                            Spacer().frame(height: 20)
                        }
                    }
                }
            }
            .navigationTitle(lz("apply")).navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "xmark").foregroundColor(TSTheme.textSecondary) } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(lz("done")) { hideKeyboard() }.foregroundColor(TSTheme.accent).fontWeight(.semibold)
                }
            }
            .onAppear { initializeAnswers() }
        }
    }

    // MARK: - Questionnaire Helpers

    private func initializeAnswers() {
        answers = call.questions.map { q in
            QuestionnaireAnswer(
                questionID: q.id,
                questionText: q.text,
                answer: ""
            )
        }
    }

    private var hasUnansweredRequired: Bool {
        for question in call.questions where question.isRequired {
            if let ans = answers.first(where: { $0.questionID == question.id }),
               ans.answer.trimmingCharacters(in: .whitespaces).isEmpty {
                return true
            }
        }
        return false
    }

    private func questionField(for idx: Int) -> some View {
        let question = call.questions[idx]
        return VStack(alignment: .leading, spacing: TSTheme.Spacing.xs) {
            HStack(spacing: 4) {
                Text(question.text)
                    .font(TSTheme.Font.body)
                    .foregroundColor(TSTheme.textPrimary)
                if question.isRequired {
                    Text("*")
                        .font(TSTheme.Font.body)
                        .foregroundColor(TSTheme.danger)
                }
            }
            if idx < answers.count {
                TextEditor(text: $answers[idx].answer)
                    .foregroundColor(TSTheme.textPrimary)
                    .frame(height: 80)
                    .padding(TSTheme.Spacing.sm)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
            }
        }
    }
}

// MARK: - Create Casting Call Sheet
struct CreateCastingCallSheet: View {
    @ObservedObject var vm: CastingCallsViewModel
    @Environment(\.dismiss) private var dismiss

    // Call type
    @State private var castingType: CastingCallType = .singleRole

    // Shared fields
    @State private var showTitle = ""
    @State private var projectTitle = ""
    @State private var realityGenre: RealityShowGenre = .adventure
    @State private var description = ""
    @State private var location = ""
    @State private var filmingDates = ""
    @State private var deadline = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    @State private var requiredLangs: [String] = []
    @State private var langInput = ""

    // Single-role fields
    @State private var singleTitle = ""
    @State private var characterDesc = ""
    @State private var ageMin = 18
    @State private var ageMax = 40
    @State private var gender = "Any"

    // Open-call roles
    @State private var roles: [RoleListing] = [RoleListing(roleName: "", persona: .theHero, genderPreference: "Any", ageMin: 18, ageMax: 40, count: 1)]
    @State private var totalCastSize = 1

    @State private var showBoostAfter = false
    @State private var postedCall: CastingCall?
    @State private var producerName = ""
    @State private var producerCompany = ""

    let genderOptions = ["Any", "Male", "Female", "Non-binary"]
    var canPost: Bool {
        !description.isEmpty && !showTitle.isEmpty &&
        (castingType == .singleRole ? !singleTitle.isEmpty : !roles.isEmpty)
    }

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {

                        // ── Casting Type Selector ──────────────
                        formSection(lz("section_casting_type")) {
                            VStack(spacing: TSTheme.Spacing.sm) {
                                ForEach(CastingCallType.allCases) { type in
                                    Button { withAnimation(.easeInOut(duration: 0.2)) { castingType = type } } label: {
                                        HStack(spacing: TSTheme.Spacing.md) {
                                            ZStack {
                                                Circle().fill(castingType == type ? TSTheme.accent.opacity(0.12) : TSTheme.surfaceSecondary).frame(width: 40, height: 40)
                                                Image(systemName: type.icon).foregroundColor(castingType == type ? TSTheme.accent : TSTheme.textTertiary)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(type.rawValue).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                                Text(type.description).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                            }
                                            Spacer()
                                            Image(systemName: castingType == type ? "checkmark.circle.fill" : "circle")
                                                .foregroundColor(castingType == type ? TSTheme.accent : TSTheme.textTertiary)
                                        }
                                        .padding(TSTheme.Spacing.md)
                                        .background(castingType == type ? TSTheme.accent.opacity(0.06) : TSTheme.surfaceSecondary)
                                        .cornerRadius(TSTheme.Radius.md)
                                        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                            .stroke(castingType == type ? TSTheme.accent.opacity(0.4) : Color.clear, lineWidth: 1))
                                    }
                                }
                            }
                        }

                        // ── Show Info ──────────────────────────
                        formSection(lz("section_show_info")) {
                            field("Show / Project Name *", text: $showTitle, placeholder: lz("title_placeholder"))
                            field("Internal Working Title", text: $projectTitle, placeholder: lz("working_title"))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(lz("show_genre")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                Picker("", selection: $realityGenre) {
                                    ForEach(RealityShowGenre.allCases) { g in
                                        Label(g.rawValue, systemImage: g.icon).tag(g)
                                    }
                                }.pickerStyle(.menu).tint(TSTheme.accent)
                            }
                            field("Filming Location", text: $location, placeholder: lz("location_placeholder"))
                            field("Filming Dates", text: $filmingDates, placeholder: lz("shoot_dates"))
                        }

                        // ── Required Languages ─────────────────
                        formSection(lz("section_lang_req")) {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("required_languages")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                HStack {
                                    TextField("Type a language and tap +", text: $langInput)
                                        .foregroundColor(TSTheme.textPrimary)
                                        .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
                                    Button {
                                        let l = langInput.trimmingCharacters(in: .whitespaces)
                                        if !l.isEmpty && !requiredLangs.contains(l) { requiredLangs.append(l) }
                                        langInput = ""
                                    } label: {
                                        Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent).font(.title3)
                                    }
                                }
                                if !requiredLangs.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack {
                                            ForEach(requiredLangs, id: \.self) { lang in
                                                HStack(spacing: 4) {
                                                    Text(lang).font(TSTheme.Font.caption).foregroundColor(TSTheme.textPrimary)
                                                    Button { requiredLangs.removeAll { $0 == lang } } label: {
                                                        Image(systemName: "xmark").font(.system(size: 9)).foregroundColor(TSTheme.textTertiary)
                                                    }
                                                }
                                                .padding(.horizontal, 10).padding(.vertical, 6)
                                                .background(TSTheme.accent.opacity(0.1))
                                                .cornerRadius(TSTheme.Radius.full)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── Description ────────────────────────
                        formSection(lz("section_show_desc")) {
                            textArea("What is this show about? *", text: $description)
                        }

                        // ── Role Details ───────────────────────
                        if castingType == .singleRole {
                            singleRoleSection
                        } else {
                            openCallSection
                        }

                        // ── Deadline ───────────────────────────
                        formSection(lz("section_deadline")) {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("application_deadline")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                DatePicker("", selection: $deadline, in: Date()..., displayedComponents: .date)
                                    .labelsHidden().tint(TSTheme.accent)
                            }
                        }

                        // ── Post Button ────────────────────────
                        Button {
                            guard let uid = FirebaseService.shared.currentUserID else { return }
                            var call = CastingCall()
                            call.producerID = uid
                            call.producerName = producerName.isEmpty ? "Producer" : producerName
                            call.producerCompany = producerCompany
                            call.castingType = castingType
                            call.showTitle = showTitle
                            call.projectTitle = projectTitle
                            call.realityGenre = realityGenre
                            call.description = description
                            call.requiredLanguages = requiredLangs
                            call.location = location
                            call.filmingDates = filmingDates
                            call.filmingLocation = location
                            call.deadline = deadline
                            if castingType == .singleRole {
                                call.title = singleTitle
                                call.characterDescription = characterDesc
                                call.ageMin = ageMin; call.ageMax = ageMax
                                call.genderPreference = gender
                                call.totalCastSize = 1
                            } else {
                                call.title = "Open Call — \(showTitle)"
                                call.roles = roles
                                call.totalCastSize = roles.reduce(0) { $0 + $1.count }
                            }
                            vm.post(call: call)
                            postedCall = call
                            showBoostAfter = true
                        } label: {
                            Label(lz("post_casting"), systemImage: "megaphone.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                        .disabled(!canPost)

                        Spacer().frame(height: 40)
                    }.padding(TSTheme.Spacing.xl)
                }
            }
            .navigationTitle(lz("new_casting_call")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark").foregroundColor(TSTheme.textSecondary) }
                }
            }
        }
        .sheet(isPresented: $showBoostAfter, onDismiss: { dismiss() }) {
            if let call = postedCall {
                BoostPaymentSheet(call: call, vm: vm, onDismiss: { dismiss() })
            }
        }
        .task {
            if let profile = await FirebaseService.shared.fetchProducerProfile() {
                producerName = profile.displayName
                producerCompany = profile.company
            }
        }
    }

    // ── Single-Role Section ──────────────────────────
    @ViewBuilder
    private var singleRoleSection: some View {
        formSection(lz("section_role_details")) {
            field("Role Title *", text: $singleTitle, placeholder: lz("role_desc"))
            textArea("Character description (optional)", text: $characterDesc)
            HStack {
                Text(lz("age_range")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                Spacer()
                Text("\(ageMin) – \(ageMax)").font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
            }
            HStack {
                Text(lz("min")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                Stepper("", value: $ageMin, in: 16...ageMax).labelsHidden()
                Spacer()
                Text(lz("max")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                Stepper("", value: $ageMax, in: ageMin...80).labelsHidden()
            }
            HStack {
                Text(lz("gender")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                Spacer()
                Picker("", selection: $gender) {
                    ForEach(genderOptions, id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.menu).tint(TSTheme.accent)
            }
        }
    }

    // ── Open-Call Section ────────────────────────────
    @ViewBuilder
    private var openCallSection: some View {
        formSection("ROLES & CAST SIZE") {
            // Summary banner
            let male = roles.filter { $0.genderPreference == "Male" }.reduce(0) { $0 + $1.count }
            let female = roles.filter { $0.genderPreference == "Female" }.reduce(0) { $0 + $1.count }
            let any = roles.filter { $0.genderPreference == "Any" || $0.genderPreference == "Non-binary" }.reduce(0) { $0 + $1.count }
            let total = roles.reduce(0) { $0 + $1.count }

            if total > 0 {
                HStack(spacing: TSTheme.Spacing.lg) {
                    summaryBadge(total, label: "Total", icon: "person.3.fill", color: TSTheme.accent)
                    if male > 0 { summaryBadge(male, label: "Male", icon: "person.fill", color: .blue) }
                    if female > 0 { summaryBadge(female, label: "Female", icon: "person.fill", color: .pink) }
                    if any > 0 { summaryBadge(any, label: "Any", icon: "person.fill", color: TSTheme.textSecondary) }
                }
                .padding(TSTheme.Spacing.md)
                .background(TSTheme.accent.opacity(0.06))
                .cornerRadius(TSTheme.Radius.md)
            }

            // Role cards
            ForEach($roles) { $role in
                RoleListingCard(role: $role, genderOptions: genderOptions, onDelete: {
                    roles.removeAll { $0.id == role.id }
                })
            }

            // Add role button
            Button {
                roles.append(RoleListing(roleName: "", persona: .theHero, genderPreference: "Any", ageMin: 18, ageMax: 40, count: 1))
            } label: {
                HStack {
                    Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent)
                    Text(lz("add_another_role")).foregroundColor(TSTheme.accent).font(TSTheme.Font.body)
                }
                .frame(maxWidth: .infinity)
                .padding(TSTheme.Spacing.md)
                .background(TSTheme.accent.opacity(0.06))
                .cornerRadius(TSTheme.Radius.md)
                .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md).stroke(TSTheme.accent.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [6])))
            }
        }
    }

    @ViewBuilder
    private func summaryBadge(_ count: Int, label: String, icon: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon).font(.system(size: 14)).foregroundColor(color)
            Text("\(count)").font(.system(size: 20, weight: .black)).foregroundColor(color)
            Text(label).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func formSection<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(title).sectionHeader()
            VStack(spacing: TSTheme.Spacing.md) { content() }
                .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
        }
    }

    @ViewBuilder
    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            TextField(placeholder, text: text)
                .foregroundColor(TSTheme.textPrimary)
                .padding(TSTheme.Spacing.md).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
        }
    }

    @ViewBuilder
    private func textArea(_ placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(placeholder).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            TextEditor(text: text)
                .foregroundColor(TSTheme.textPrimary).frame(height: 90)
                .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
        }
    }
}

// MARK: - Role Listing Card (for Open Calls)
struct RoleListingCard: View {
    @Binding var role: RoleListing
    let genderOptions: [String]
    let onDelete: () -> Void
    @State private var isExpanded = true

    var body: some View {
        VStack(spacing: 0) {
            // Header
            Button { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } } label: {
                HStack(spacing: TSTheme.Spacing.sm) {
                    ZStack {
                        Circle().fill(role.persona.color.opacity(0.15)).frame(width: 32, height: 32)
                        Image(systemName: role.persona.icon).font(.system(size: 14)).foregroundColor(role.persona.color)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(role.roleName.isEmpty ? "New Role" : role.roleName)
                            .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                        Text("\(role.genderPreference) · \(role.ageMin)–\(role.ageMax) · \(role.count) person\(role.count > 1 ? "s" : "")")
                            .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                    }
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
                }
                .padding(TSTheme.Spacing.md)
            }

            if isExpanded {
                VStack(spacing: TSTheme.Spacing.md) {
                    Divider().background(TSTheme.border.opacity(0.5))

                    // Role name
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lz("role_name")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                        TextField("Name or type of role", text: $role.roleName)
                            .foregroundColor(TSTheme.textPrimary)
                            .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
                    }

                    // Persona
                    VStack(alignment: .leading, spacing: 4) {
                        Text("On-Screen Persona").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                        Picker("", selection: $role.persona) {
                            ForEach(Archetype.allCases) { a in Text(a.rawValue).tag(a) }
                        }.pickerStyle(.menu).tint(TSTheme.accent)
                    }

                    // Gender
                    HStack {
                        Text(lz("gender")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        Spacer()
                        Picker("", selection: $role.genderPreference) {
                            ForEach(genderOptions, id: \.self) { Text($0).tag($0) }
                        }.pickerStyle(.menu).tint(TSTheme.accent)
                    }

                    // Age range
                    HStack {
                        Text(lz("age_range")).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        Spacer()
                        Text("\(role.ageMin) – \(role.ageMax)").font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                    }
                    HStack {
                        Text(lz("min")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                        Stepper("", value: $role.ageMin, in: 16...role.ageMax).labelsHidden()
                        Spacer()
                        Text(lz("max")).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                        Stepper("", value: $role.ageMax, in: role.ageMin...80).labelsHidden()
                    }

                    // Count
                    HStack {
                        Text("People needed for this role").font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        Spacer()
                        Stepper("\(role.count)", value: $role.count, in: 1...50)
                            .foregroundColor(TSTheme.textPrimary)
                    }

                    // Notes
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notes (optional)").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                        TextField("Any special requirements for this role", text: $role.notes)
                            .foregroundColor(TSTheme.textPrimary)
                            .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
                    }

                    // Delete
                    Button(role: .destructive) { onDelete() } label: {
                        HStack {
                            Spacer()
                            Label("Remove Role", systemImage: "trash").font(TSTheme.Font.caption).foregroundColor(TSTheme.danger)
                            Spacer()
                        }
                    }
                }
                .padding(TSTheme.Spacing.md)
            }
        }
        .background(TSTheme.surfaceSecondary)
        .cornerRadius(TSTheme.Radius.md)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md).stroke(TSTheme.border.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - Boost Payment Sheet

// MARK: - My Post Card (producer's own listings with applicant count)

struct MyPostCard: View {
    let call: CastingCall
    @ObservedObject var vm: CastingCallsViewModel
    @StateObject private var appService = ApplicationService.shared
    @EnvironmentObject private var payment: PaymentService
    @EnvironmentObject private var authVM: AuthViewModel
    @State private var showApplicants = false
    @State private var showEdit = false

    /// Live call from VM; falls back to passed snapshot
    private var liveCall: CastingCall { vm.calls.first(where: { $0.id == call.id }) ?? call }

    var apps: [CastingApplication] { appService.applications(for: call.id) }
    var appCount: Int { apps.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // Header: title + genre badge
            HStack(alignment: .top, spacing: TSTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(liveCall.title)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                        .lineLimit(2)
                    Text(liveCall.showTitle.isEmpty ? liveCall.realityGenre.rawValue : liveCall.showTitle)
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
                // Boosted badge
                if liveCall.isBoosted {
                    HStack(spacing: 3) {
                        Image(systemName: "bolt.fill").font(.system(size: 9))
                        Text("BOOSTED").font(.system(size: 9, weight: .black)).tracking(0.5)
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(TSTheme.accent)
                    .clipShape(Capsule())
                }
                // Edit button
                Button { showEdit = true } label: {
                    Image(systemName: "pencil.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(TSTheme.accent.opacity(0.8))
                }
            }
            .padding(TSTheme.Spacing.md)

            Divider().padding(.horizontal, TSTheme.Spacing.md)

            // Stats row
            HStack(spacing: TSTheme.Spacing.lg) {
                // Deadline
                VStack(alignment: .leading, spacing: 2) {
                    Text(lz("deadline"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(TSTheme.textTertiary)
                        .textCase(.uppercase)
                    Text(liveCall.deadline, format: .dateTime.day().month(.abbreviated).year())
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                }

                Spacer()

                // Applicant count — tappable
                Button { showApplicants = true } label: {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(appCount > 0 ? TSTheme.accent.opacity(0.12) : TSTheme.surfaceSecondary)
                                .frame(width: 32, height: 32)
                            Image(systemName: "person.fill.badge.plus")
                                .font(.system(size: 14))
                                .foregroundColor(appCount > 0 ? TSTheme.accent : TSTheme.textTertiary)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(appCount)")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(appCount > 0 ? TSTheme.accent : TSTheme.textTertiary)
                            Text(lz("applicants"))
                                .font(.system(size: 10))
                                .foregroundColor(TSTheme.textTertiary)
                        }
                        if appCount > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11))
                                .foregroundColor(TSTheme.accent)
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.md)
                    .padding(.vertical, TSTheme.Spacing.sm)
                    .background(appCount > 0 ? TSTheme.accent.opacity(0.06) : TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                    .overlay(
                        RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                            .stroke(appCount > 0 ? TSTheme.accent.opacity(0.25) : TSTheme.border, lineWidth: 0.5)
                    )
                }
                .disabled(appCount == 0)
            }
            .padding(.horizontal, TSTheme.Spacing.md)
            .padding(.vertical, TSTheme.Spacing.sm)
        }
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(
            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(TSTheme.border, lineWidth: 0.5)
        )
        .sheet(isPresented: $showApplicants) {
            MyPostApplicantsView(call: liveCall)
                .environmentObject(payment)
                .environmentObject(authVM)
        }
        .sheet(isPresented: $showEdit) {
            EditCastingCallSheet(call: liveCall, vm: vm)
        }
    }
}

// MARK: - Applicants Sheet for Producer's Own Post

struct MyPostApplicantsView: View {
    let call: CastingCall
    @StateObject private var appService = ApplicationService.shared
    @EnvironmentObject private var feedVM: DiscoveryFeedViewModel
    @EnvironmentObject private var payment: PaymentService
    @EnvironmentObject private var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTalent: TalentProfile? = nil
    @State private var isLoadingTalent = false
    @State private var showInviteSheet = false

    var apps: [CastingApplication] { appService.applications(for: call.id) }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                if apps.isEmpty {
                    VStack(spacing: TSTheme.Spacing.md) {
                        Image(systemName: "person.3")
                            .font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                        Text(lz("no_applications_yet"))
                            .font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                        Text(lz("no_applications_desc"))
                            .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                            .multilineTextAlignment(.center).padding(.horizontal, 40)
                    }
                } else {
                    List {
                        Section {
                            HStack {
                                Image(systemName: "person.fill.badge.plus")
                                    .foregroundColor(TSTheme.accent)
                                Text("\(apps.count) \(lz("applicants"))")
                                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                let shortlisted = apps.filter { $0.status == .shortlisted }.count
                                if shortlisted > 0 {
                                    Label("\(shortlisted)", systemImage: "star.fill")
                                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                                }
                            }
                        }
                        .listRowBackground(TSTheme.accent.opacity(0.06))

                        Section {
                            ForEach(apps) { app in
                                ApplicantProfileRow(app: app) {
                                    Task {
                                        isLoadingTalent = true
                                        // Firestore'dan gerçek profili yükle
                                        if let profile = await FirebaseService.shared.fetchTalentProfile(uid: app.talentID) {
                                            selectedTalent = profile
                                        } else {
                                            // Fallback — temel bilgilerle göster
                                            var p = TalentProfile()
                                            p.id = app.talentID
                                            p.firstName = app.talentName.components(separatedBy: " ").first ?? app.talentName
                                            p.lastName  = app.talentName.components(separatedBy: " ").dropFirst().joined(separator: " ")
                                            p.profilePhotoURL = app.talentPhotoURL
                                            selectedTalent = p
                                        }
                                        isLoadingTalent = false
                                    }
                                }
                            }
                        }
                        .listRowBackground(TSTheme.surfacePrimary)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }

                if isLoadingTalent {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    ProgressView().tint(TSTheme.accent).scaleEffect(1.5)
                }
            }
            .navigationTitle(call.title.isEmpty ? lz("applicants") : call.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showInviteSheet = true } label: {
                        Label("Invite", systemImage: "paperplane.fill")
                            .foregroundColor(TSTheme.accent)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }.foregroundColor(TSTheme.accent)
                }
            }
            .sheet(isPresented: $showInviteSheet) {
                InviteTalentSheet(call: call)
                    .environmentObject(feedVM)
            }
            .sheet(item: $selectedTalent) { talent in
                TalentDetailView(
                    talent: talent,
                    isShortlisted: false,
                    onToggleShortlist: {}
                )
                .environmentObject(payment)
                .environmentObject(authVM)
            }
            .task {
                let producerID = FirebaseService.shared.currentUserID ?? ""
                appService.startProducerListener(callID: call.id, producerID: producerID)
            }
        }
    }
}

// ── Applicant row with status control + profile tap ──────────────────────────

struct ApplicantProfileRow: View {
    let app: CastingApplication
    let onTapProfile: () -> Void
    @StateObject private var appService = ApplicationService.shared

    var body: some View {
        HStack(spacing: TSTheme.Spacing.md) {

            // Avatar — tapping opens profile
            Button(action: onTapProfile) {
                Circle()
                    .fill(TSTheme.accent.opacity(0.15))
                    .frame(width: 46, height: 46)
                    .overlay(
                        Text(app.talentName.prefix(1).uppercased())
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(TSTheme.accent)
                    )
            }

            // Info
            VStack(alignment: .leading, spacing: 3) {
                Button(action: onTapProfile) {
                    HStack(spacing: 4) {
                        Text(app.talentName)
                            .font(TSTheme.Font.headline)
                            .foregroundColor(TSTheme.textPrimary)
                        Image(systemName: "arrow.up.right.circle")
                            .font(.system(size: 11))
                            .foregroundColor(TSTheme.accent)
                    }
                }
                Text(app.appliedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                if !app.coverNote.isEmpty {
                    Text(app.coverNote)
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Status menu
            Menu {
                ForEach([
                    CastingApplication.ApplicationStatus.viewed,
                    .shortlisted,
                    .rejected
                ], id: \.rawValue) { status in
                    Button {
                        appService.updateStatus(app.id, callID: app.castingCallID, status: status)
                    } label: {
                        Label(status.localizedName, systemImage: status.icon)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: app.status.icon)
                    Text(app.status.localizedName).font(TSTheme.Font.micro)
                }
                .foregroundColor(app.status.color)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(app.status.color.opacity(0.12))
                .cornerRadius(TSTheme.Radius.full)
            }
        }
        .padding(.vertical, 4)
    }
}


// MARK: - Edit Casting Call Sheet

struct EditCastingCallSheet: View {
    let call: CastingCall
    @ObservedObject var vm: CastingCallsViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showTitle: String
    @State private var projectTitle: String
    @State private var description: String
    @State private var location: String
    @State private var filmingDates: String
    @State private var deadline: Date
    @State private var realityGenre: RealityShowGenre
    @State private var singleTitle: String
    @State private var characterDesc: String
    @State private var ageMin: Int
    @State private var ageMax: Int
    @State private var gender: String

    init(call: CastingCall, vm: CastingCallsViewModel) {
        self.call = call
        self.vm   = vm
        _showTitle    = State(initialValue: call.showTitle)
        _projectTitle = State(initialValue: call.projectTitle)
        _description  = State(initialValue: call.description)
        _location     = State(initialValue: call.location)
        _filmingDates = State(initialValue: call.filmingDates)
        _deadline     = State(initialValue: call.deadline)
        _realityGenre = State(initialValue: call.realityGenre)
        _singleTitle  = State(initialValue: call.title)
        _characterDesc = State(initialValue: call.characterDescription)
        _ageMin       = State(initialValue: call.ageMin)
        _ageMax       = State(initialValue: call.ageMax)
        _gender       = State(initialValue: call.genderPreference)
    }

    var canSave: Bool {
        !showTitle.trimmingCharacters(in: .whitespaces).isEmpty &&
        !description.trimmingCharacters(in: .whitespaces).isEmpty
    }

    let genderOptions = ["Any", "Male", "Female", "Non-binary"]

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {

                        // ── Show Info ──────────────────────────
                        editSection(lz("section_show_info")) {
                            editField(lz("show_title"), text: $showTitle, placeholder: lz("title_placeholder"))
                            editField(lz("working_title_label"), text: $projectTitle, placeholder: lz("working_title"))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(lz("show_genre")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                Picker("", selection: $realityGenre) {
                                    ForEach(RealityShowGenre.allCases) { g in
                                        Label(g.rawValue, systemImage: g.icon).tag(g)
                                    }
                                }.pickerStyle(.menu).tint(TSTheme.accent)
                            }
                            editField(lz("filming_location"), text: $location, placeholder: lz("location_placeholder"))
                            editField(lz("filming_dates"), text: $filmingDates, placeholder: lz("shoot_dates"))
                        }

                        // ── Description ────────────────────────
                        editSection(lz("section_show_desc")) {
                            editTextArea(lz("description_label"), text: $description)
                        }

                        // ── Role Details ───────────────────────
                        if call.castingType == .singleRole {
                            editSection(lz("section_role_details")) {
                                editField(lz("role_title"), text: $singleTitle, placeholder: lz("role_title_placeholder"))
                                editTextArea(lz("character_desc"), text: $characterDesc)
                                HStack(spacing: TSTheme.Spacing.md) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(lz("age_min")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                        Stepper("\(ageMin)", value: $ageMin, in: 16...ageMax)
                                            .foregroundColor(TSTheme.textPrimary)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(lz("age_max")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                        Stepper("\(ageMax)", value: $ageMax, in: ageMin...80)
                                            .foregroundColor(TSTheme.textPrimary)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(lz("gender_pref")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                    Picker("", selection: $gender) {
                                        ForEach(genderOptions, id: \.self) { Text($0).tag($0) }
                                    }.pickerStyle(.segmented)
                                }
                            }
                        }

                        // ── Deadline ───────────────────────────
                        editSection(lz("section_deadline")) {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("application_deadline")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                DatePicker("", selection: $deadline, in: Date()..., displayedComponents: .date)
                                    .labelsHidden().tint(TSTheme.accent)
                            }
                        }

                        // ── Save Button ────────────────────────
                        Button {
                            var updated = call
                            updated.showTitle         = showTitle.trimmingCharacters(in: .whitespaces)
                            updated.projectTitle      = projectTitle
                            updated.description       = description.trimmingCharacters(in: .whitespaces)
                            updated.location          = location
                            updated.filmingDates      = filmingDates
                            updated.filmingLocation   = location
                            updated.deadline          = deadline
                            updated.realityGenre      = realityGenre
                            if call.castingType == .singleRole {
                                updated.title              = singleTitle.isEmpty ? showTitle : singleTitle
                                updated.characterDescription = characterDesc
                                updated.ageMin             = ageMin
                                updated.ageMax             = ageMax
                                updated.genderPreference   = gender
                            }
                            vm.update(call: updated)
                            dismiss()
                        } label: {
                            Label(lz("save_changes"), systemImage: "checkmark.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                        .disabled(!canSave)

                        Spacer().frame(height: 40)
                    }
                    .padding(TSTheme.Spacing.xl)
                }
            }
            .navigationTitle(lz("edit_casting_call"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private func editSection<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(title)
                .font(TSTheme.Font.captionBold)
                .foregroundColor(TSTheme.textTertiary)
                .textCase(.uppercase)
                .tracking(0.8)
            VStack(spacing: TSTheme.Spacing.sm) { content() }
                .padding(TSTheme.Spacing.md)
                .background(TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.lg)
        }
    }

    private func editField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            TextField(placeholder, text: text)
                .foregroundColor(TSTheme.textPrimary)
                .padding(TSTheme.Spacing.sm)
                .background(TSTheme.surfaceSecondary)
                .cornerRadius(TSTheme.Radius.sm)
        }
    }

    private func editTextArea(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            TextEditor(text: text)
                .foregroundColor(TSTheme.textPrimary)
                .frame(minHeight: 100)
                .padding(TSTheme.Spacing.sm)
                .background(TSTheme.surfaceSecondary)
                .cornerRadius(TSTheme.Radius.sm)
        }
    }
}

struct BoostPaymentSheet: View {
    let call: CastingCall
    @ObservedObject var vm: CastingCallsViewModel
    var onDismiss: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPlan: BoostPlan = .tenDays
    @State private var isPurchasing = false
    @State private var purchased = false

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                VStack(spacing: TSTheme.Spacing.xl) {
                    if purchased {
                        VStack(spacing: TSTheme.Spacing.md) {
                            Image(systemName: "bolt.circle.fill").font(.system(size: 56)).foregroundStyle(TSTheme.accentGradient)
                            Text(lz("boosted")).font(TSTheme.Font.title).foregroundColor(TSTheme.textPrimary)
                            Text("Your listing is now featured at the top for \(selectedPlan.days) days.")
                                .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).multilineTextAlignment(.center)
                        }.padding(.top, 40)
                        Spacer()
                        Button(lz("done")) { dismiss(); onDismiss?() }.buttonStyle(GlowButtonStyle()).padding(.horizontal, TSTheme.Spacing.xl)
                    } else {
                        VStack(spacing: TSTheme.Spacing.sm) {
                            Image(systemName: "bolt.fill").font(.system(size: 40)).foregroundStyle(TSTheme.accentGradient)
                            Text("Boost This Listing").font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                            Text("Featured listings appear at the top and get 5x more views.").font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary).multilineTextAlignment(.center)
                        }.padding(.horizontal, TSTheme.Spacing.xl).padding(.top, TSTheme.Spacing.xl)

                        VStack(spacing: TSTheme.Spacing.sm) {
                            ForEach(BoostPlan.allCases) { plan in
                                boostOption(plan)
                            }
                        }.padding(.horizontal, TSTheme.Spacing.xl)

                        Spacer()

                        VStack(spacing: TSTheme.Spacing.sm) {
                            Button {
                                isPurchasing = true
                                Task {
                                    let success = await vm.boost(call, plan: selectedPlan)
                                    isPurchasing = false
                                    if success { withAnimation { purchased = true } }
                                }
                            } label: {
                                Group {
                                    if isPurchasing { ProgressView().tint(.white) }
                                    else { Text("Boost for \(selectedPlan.price)").fontWeight(.semibold).frame(maxWidth: .infinity) }
                                }
                            }.buttonStyle(GlowButtonStyle()).disabled(isPurchasing)

                            Button { dismiss(); onDismiss?() } label: {
                                Text(lz("no_boost"))
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(TSTheme.surfacePrimary)
                                    .cornerRadius(TSTheme.Radius.md)
                                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                        .stroke(TSTheme.border, lineWidth: 0.5))
                            }
                        }.padding(.horizontal, TSTheme.Spacing.xl).padding(.bottom, TSTheme.Spacing.xl)
                    }
                }
            }
            .navigationTitle("").toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !purchased { Button { dismiss(); onDismiss?() } label: { Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary) } }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func boostOption(_ plan: BoostPlan) -> some View {
        let isSelected = selectedPlan == plan
        Button { selectedPlan = plan } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.rawValue).font(TSTheme.Font.headline).foregroundColor(isSelected ? TSTheme.textPrimary : TSTheme.textSecondary)
                    Text("Featured for \(plan.days) days").font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                }
                Spacer()
                Text(plan.price).font(TSTheme.Font.title2).foregroundColor(isSelected ? TSTheme.accent : TSTheme.textSecondary).fontWeight(.bold)
                if isSelected { Image(systemName: "checkmark.circle.fill").foregroundColor(TSTheme.accent) }
            }
            .padding(TSTheme.Spacing.lg).background(isSelected ? TSTheme.accent.opacity(0.08) : TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(isSelected ? TSTheme.accent : TSTheme.border, lineWidth: isSelected ? 1.5 : 0.5))
        }
    }
}

// MARK: - Mock Data
// MARK: - Mock Data
extension CastingCall {
    static let mockCalls: [CastingCall] = [
        {
            var c = CastingCall()
            c.producerName = "Sarah Kline"; c.producerCompany = "Kline Productions"
            c.title = "Fearless Female Adventurer, 20s"
            c.projectTitle = "Wild Frontiers Season 2"
            c.realityGenre = .adventure
            c.description = "Looking for a charismatic, fearless young woman for our adventure survival series. Must be physically fit and thrive under pressure in the wild."
            c.characterDescription = "The Wild Card — bold, unpredictable, natural leader. Reality experience a plus but not required."
            c.ageMin = 20; c.ageMax = 28; c.genderPreference = "Female"
            c.desiredPersonas = [.theWildCard, .theCompetitor]
            c.languages = ["English"]; c.location = "Istanbul / Remote"
            c.isBoosted = true; c.boostPlan = .tenDays
            c.boostExpiresAt = Calendar.current.date(byAdding: .day, value: 8, to: Date())
            return c
        }(),
        {
            var c = CastingCall()
            c.producerName = "Marco Vitale"; c.producerCompany = "Vitale Productions"
            c.title = "The Villain — Dating Show Strategist"
            c.projectTitle = "Love or Lies"
            c.realityGenre = .dating
            c.description = "Seeking a charismatic, strategic contestant who's not afraid to play the villain in our upcoming dating show. Must be photogenic and quick-witted."
            c.ageMin = 25; c.ageMax = 38; c.genderPreference = "Any"
            c.desiredPersonas = [.theVillain, .theStrategist, .theFlirt]
            c.location = "Milan, Italy"
            return c
        }(),
        {
            var c = CastingCall()
            c.producerName = "Lena Park"; c.producerCompany = "Park Media"
            c.title = "Bilingual Cooking Show Contestant"
            c.projectTitle = "Kitchen Clash International"
            c.realityGenre = .cooking
            c.description = "Looking for a passionate cook for our international cooking competition. Bilingual contestants preferred."
            c.ageMin = 22; c.ageMax = 50; c.genderPreference = "Any"
            c.desiredPersonas = [.theCompetitor, .theOverdog]
            c.languages = ["Turkish", "English"]; c.location = "Istanbul"
            return c
        }(),
        {
            var c = CastingCall()
            c.producerName = "James Ford"; c.producerCompany = "FordTV"
            c.title = "Entrepreneurs for Business Reality Show"
            c.projectTitle = "The Next Big Thing"
            c.realityGenre = .business
            c.description = "A Dragons Den-style format seeking real entrepreneurs with genuine business ideas and passion. No actors — authentic people only."
            c.ageMin = 21; c.ageMax = 55; c.genderPreference = "Any"
            c.desiredPersonas = [.theStrategist, .theLeader, .theUndertdog]
            c.location = "London, UK / Remote"
            return c
        }()
    ]
}
