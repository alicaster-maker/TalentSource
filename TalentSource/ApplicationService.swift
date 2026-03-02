// ApplicationService.swift
// TalentSource — Casting Application Management (Firestore)

import SwiftUI
import Combine
import FirebaseFirestore

// MARK: - Application Model

// MARK: - Questionnaire Models

struct CastingQuestion: Identifiable, Codable {
    var id: String = UUID().uuidString
    var text: String = ""
    var isRequired: Bool = false
}

struct QuestionnaireAnswer: Identifiable, Codable {
    var id: String = UUID().uuidString
    var questionID: String = ""
    var questionText: String = ""
    var answer: String = ""
}

struct CastingApplication: Identifiable, Codable {
    var id: String = UUID().uuidString
    var castingCallID: String
    var castingCallTitle: String
    var producerID: String
    var producerName: String

    var talentID: String
    var talentName: String
    var talentPhotoURL: String?

    var coverNote: String = ""
    var questionnaireAnswers: [QuestionnaireAnswer] = []
    var appliedAt: Date = Date()
    var status: ApplicationStatus = .pending

    enum ApplicationStatus: String, Codable {
        case pending   = "Pending"
        case viewed    = "Viewed"
        case shortlisted = "Shortlisted"
        case accepted  = "Accepted"
        case rejected  = "Not Selected"
        case withdrawn = "Withdrawn"

        var icon: String {
            switch self {
            case .pending:     return "clock"
            case .viewed:      return "eye.fill"
            case .shortlisted: return "star.fill"
            case .accepted:    return "checkmark.circle.fill"
            case .rejected:    return "xmark.circle"
            case .withdrawn:   return "arrow.uturn.backward"
            }
        }
        var color: Color {
            switch self {
            case .pending:     return TSTheme.textTertiary
            case .viewed:      return TSTheme.info
            case .shortlisted: return TSTheme.accent
            case .accepted:    return TSTheme.success
            case .rejected:    return TSTheme.danger
            case .withdrawn:   return TSTheme.textTertiary
            }
        }
        var localizedName: String {
            switch self {
            case .pending:     return lz("app_status_pending")
            case .viewed:      return lz("app_status_viewed")
            case .shortlisted: return lz("app_status_shortlisted")
            case .accepted:    return "Accepted"
            case .rejected:    return lz("app_status_rejected")
            case .withdrawn:   return "Withdrawn"
            }
        }
    }
}

// MARK: - Application Service

@MainActor
final class ApplicationService: ObservableObject {
    static let shared = ApplicationService()

    @Published private(set) var applications: [CastingApplication] = []

    private var talentListener: ListenerRegistration?
    private var producerListeners: [String: ListenerRegistration] = [:]

    private init() {
        NotificationCenter.default.addObserver(
            forName: .tsSignOut, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.stopListeners() }
        }
    }

    // MARK: - Listeners

    func startTalentListener(talentID: String) {
        talentListener?.remove()
        let db = Firestore.firestore()
        talentListener = db.collectionGroup("applications")
            .whereField("talentID", isEqualTo: talentID)
            .addSnapshotListener { [weak self] snap, error in
                guard let self else { return }
                if let error {
                    print("⚠️ [Applications] Talent listener error: \(error.localizedDescription)")
                    return
                }
                guard let snap else { return }
                self.applications = snap.documents.compactMap { Self.decode($0) }
                    .sorted { $0.appliedAt > $1.appliedAt }
                print("✅ [Applications] Talent loaded \(self.applications.count) apps")
            }
    }

    func startProducerListener(callID: String, producerID: String) {
        producerListeners[callID]?.remove()
        producerListeners.removeValue(forKey: callID)

        let db = Firestore.firestore()
        let ref = db.collection("castingCalls")
            .document(callID)
            .collection("applications")
        producerListeners[callID] = ref
            .addSnapshotListener { [weak self] snap, error in
                guard let self else { return }
                if let error {
                    print("⚠️ [Applications] Producer listener error: \(error.localizedDescription)")
                    return
                }
                guard let snap else { return }
                let incoming = snap.documents.compactMap { Self.decode($0) }
                    .sorted { $0.appliedAt > $1.appliedAt }
                let otherApps = self.applications.filter { $0.castingCallID != callID }
                self.applications = otherApps + incoming
                print("✅ [Applications] Producer loaded \(incoming.count) apps for call: \(callID)")
            }
    }

    func stopListeners() {
        talentListener?.remove()
        talentListener = nil
        producerListeners.values.forEach { $0.remove() }
        producerListeners.removeAll()
        applications = []
    }

    // MARK: - Public API

    func hasApplied(talentID: String, callID: String) -> Bool {
        applications.contains { $0.talentID == talentID && $0.castingCallID == callID }
    }

    func applications(for callID: String) -> [CastingApplication] {
        applications.filter { $0.castingCallID == callID }
            .sorted { $0.appliedAt > $1.appliedAt }
    }

    func applications(byTalent talentID: String) -> [CastingApplication] {
        applications.filter { $0.talentID == talentID }
            .sorted { $0.appliedAt > $1.appliedAt }
    }

    @discardableResult
    func apply(
        call: CastingCall,
        talentID: String,
        talentName: String,
        talentPhotoURL: String? = nil,
        coverNote: String,
        questionnaireAnswers: [QuestionnaireAnswer] = []
    ) async -> CastingApplication? {
        guard !hasApplied(talentID: talentID, callID: call.id) else { return nil }

        var app = CastingApplication(
            castingCallID: call.id,
            castingCallTitle: call.title,
            producerID: call.producerID,
            producerName: call.producerName,
            talentID: talentID,
            talentName: talentName,
            talentPhotoURL: talentPhotoURL,
            coverNote: coverNote,
            questionnaireAnswers: questionnaireAnswers
        )
        app.id = talentID

        // Update local cache FIRST (optimistic) so hasApplied returns true immediately
        if let idx = applications.firstIndex(where: { $0.talentID == talentID && $0.castingCallID == call.id }) {
            applications[idx] = app
        } else {
            applications.insert(app, at: 0)
        }

        await save(app)

        NotificationService.shared.sendApplicationNotification(
            talentName: talentName,
            callTitle: call.title
        )

        return app
    }

    func withdraw(talentID: String, callID: String) {
        guard let idx = applications.firstIndex(where: { $0.talentID == talentID && $0.castingCallID == callID }) else {
            print("⚠️ [Applications] Withdraw failed: no local app found for talent=\(talentID) call=\(callID)")
            print("⚠️ [Applications] Local apps: \(applications.map { "t=\($0.talentID) c=\($0.castingCallID)" })")
            return
        }
        var updated = applications[idx]
        updated.status = .withdrawn
        applications[idx] = updated
        Task { await save(updated) }
    }

    func updateStatus(_ applicationID: String, callID: String, status: CastingApplication.ApplicationStatus) {
        guard let idx = applications.firstIndex(where: { $0.id == applicationID && $0.castingCallID == callID }) else { return }
        var updated = applications[idx]
        updated.status = status
        applications[idx] = updated
        Task { await save(updated) }

        // Send notification for all meaningful status changes
        switch status {
        case .shortlisted:
            NotificationService.shared.sendShortlistedNotification(callTitle: updated.castingCallTitle)
            FollowService.writeActivityItem(
                recipientUID: updated.talentID,
                type: "application_status",
                actorName: updated.castingCallTitle,
                actorUID: "",
                message: "You were shortlisted for \(updated.castingCallTitle)",
                relatedID: updated.castingCallID
            )
        case .accepted:
            NotificationService.shared.sendApplicationStatusNotification(
                status: "accepted",
                callTitle: updated.castingCallTitle
            )
            FollowService.writeActivityItem(
                recipientUID: updated.talentID,
                type: "application_status",
                actorName: updated.castingCallTitle,
                actorUID: "",
                message: "Your application for \(updated.castingCallTitle) was accepted!",
                relatedID: updated.castingCallID
            )
        case .rejected:
            NotificationService.shared.sendApplicationStatusNotification(
                status: "rejected",
                callTitle: updated.castingCallTitle
            )
            FollowService.writeActivityItem(
                recipientUID: updated.talentID,
                type: "application_status",
                actorName: updated.castingCallTitle,
                actorUID: "",
                message: "Your application for \(updated.castingCallTitle) was not selected",
                relatedID: updated.castingCallID
            )
        case .viewed:
            NotificationService.shared.sendApplicationStatusNotification(
                status: "viewed",
                callTitle: updated.castingCallTitle
            )
            FollowService.writeActivityItem(
                recipientUID: updated.talentID,
                type: "application_status",
                actorName: updated.castingCallTitle,
                actorUID: "",
                message: "Your application for \(updated.castingCallTitle) was viewed",
                relatedID: updated.castingCallID
            )
        default:
            break
        }
    }

    // MARK: - Firestore

    private func save(_ app: CastingApplication) async {
        let db = Firestore.firestore()
        guard let jsonData = try? JSONEncoder().encode(app),
              var dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return }
        if let epoch = dict["appliedAt"] as? TimeInterval {
            dict["appliedAt"] = Timestamp(date: Date(timeIntervalSince1970: epoch))
        }
        let docRef = db.collection("castingCalls")
            .document(app.castingCallID)
            .collection("applications")
            .document(app.talentID)
        try? await docRef.setData(dict, merge: false)
        print("✅ [Applications] Saved: \(app.castingCallID)/\(app.talentID)")
    }

    private func delete(_ app: CastingApplication) async {
        let db = Firestore.firestore()
        let docRef = db.collection("castingCalls")
            .document(app.castingCallID)
            .collection("applications")
            .document(app.talentID)
        do {
            try await docRef.delete()
            print("🗑️ [Applications] Deleted: \(app.castingCallID)/\(app.talentID)")
        } catch {
            print("❌ [Applications] Delete failed: \(error.localizedDescription)")
            // Re-add to local array since Firestore delete failed
            if !applications.contains(where: { $0.talentID == app.talentID && $0.castingCallID == app.castingCallID }) {
                applications.insert(app, at: 0)
            }
        }
    }

    private static func decode(_ doc: DocumentSnapshot) -> CastingApplication? {
        guard var data = doc.data() else { return nil }
        if let ts = data["appliedAt"] as? Timestamp {
            data["appliedAt"] = ts.dateValue().timeIntervalSince1970
        }
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
              var app = try? JSONDecoder().decode(CastingApplication.self, from: jsonData) else { return nil }
        app.id = doc.documentID
        return app
    }
}

// MARK: - Producer Applications View

struct ProducerApplicationsView: View {
    let call: CastingCall
    @ObservedObject var castingVM: CastingCallsViewModel
    @StateObject private var appService = ApplicationService.shared
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedApp: CastingApplication? = nil

    /// Live title from VM; falls back to snapshot
    private var liveTitle: String {
        castingVM.calls.first(where: { $0.id == call.id })?.title ?? call.title
    }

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
                            HStack(spacing: TSTheme.Spacing.sm) {
                                Image(systemName: "person.fill.badge.plus")
                                    .foregroundColor(TSTheme.accent)
                                Text("\(apps.count) \(lz("applications"))")
                                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                let shortlisted = apps.filter { $0.status == .shortlisted }.count
                                if shortlisted > 0 {
                                    Label("\(shortlisted)", systemImage: "star.fill")
                                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                                }
                            }
                        }.listRowBackground(TSTheme.accent.opacity(0.06))

                        Section {
                            ForEach(apps) { app in
                                ApplicationRow(app: app)
                                    .onTapGesture { selectedApp = app }
                            }
                        }.listRowBackground(TSTheme.surfacePrimary)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(liveTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(TSTheme.textTertiary)
                    }
                }
            }
            .sheet(item: $selectedApp) { app in
                ApplicationDetailSheet(app: app)
                    .environmentObject(authVM)
            }
            .task {
                let producerID = FirebaseService.shared.currentUserID ?? ""
                appService.startProducerListener(callID: call.id, producerID: producerID)
            }
        }
    }
}

// MARK: - Application Row

struct ApplicationRow: View {
    let app: CastingApplication

    var body: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            if let photoURL = app.talentPhotoURL, !photoURL.isEmpty {
                TSAsyncImage(url: photoURL, size: 44)
            } else {
                Circle()
                    .fill(TSTheme.accent.opacity(0.15))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Text(app.talentName.prefix(1).uppercased())
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(TSTheme.accent)
                    )
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(app.talentName)
                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                Text(app.appliedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                if !app.coverNote.isEmpty {
                    Text(app.coverNote)
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: app.status.icon)
                Text(app.status.localizedName)
                    .font(TSTheme.Font.micro)
            }
            .foregroundColor(app.status.color)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(app.status.color.opacity(0.12))
            .cornerRadius(TSTheme.Radius.full)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Application Detail Sheet (Producer)

struct ApplicationDetailSheet: View {
    let app: CastingApplication
    @StateObject private var appService = ApplicationService.shared
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var talentProfile: TalentProfile? = nil
    @State private var showTalentDetail = false
    @State private var isLoadingProfile = false

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {

                        HStack(spacing: TSTheme.Spacing.md) {
                            if let photoURL = app.talentPhotoURL, !photoURL.isEmpty {
                                TSAsyncImage(url: photoURL, size: 64)
                            } else {
                                Circle()
                                    .fill(TSTheme.accent.opacity(0.15))
                                    .frame(width: 64, height: 64)
                                    .overlay(
                                        Text(app.talentName.prefix(1).uppercased())
                                            .font(.system(size: 26, weight: .bold))
                                            .foregroundColor(TSTheme.accent)
                                    )
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(app.talentName)
                                    .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                                Text(lz("applied_on") + " " + app.appliedAt.formatted(date: .long, time: .omitted))
                                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.lg)
                        .padding(.top, TSTheme.Spacing.lg)

                        if !app.coverNote.isEmpty {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("cover_note")).sectionHeader()
                                Text(app.coverNote)
                                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                                    .padding(TSTheme.Spacing.md)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(TSTheme.surfacePrimary)
                                    .cornerRadius(TSTheme.Radius.md)
                            }.padding(.horizontal, TSTheme.Spacing.lg)
                        }

                        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                            Text(lz("application_status")).sectionHeader()
                            HStack(spacing: TSTheme.Spacing.sm) {
                                ForEach([
                                    CastingApplication.ApplicationStatus.viewed,
                                    .shortlisted,
                                    .rejected
                                ], id: \.rawValue) { status in
                                    Button {
                                        appService.updateStatus(app.id, callID: app.castingCallID, status: status)
                                        dismiss()
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: status.icon)
                                            Text(status.localizedName).font(TSTheme.Font.caption)
                                        }
                                        .foregroundColor(app.status == status ? .white : status.color)
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(app.status == status ? status.color : status.color.opacity(0.12))
                                        .cornerRadius(TSTheme.Radius.full)
                                    }
                                }
                            }
                        }.padding(.horizontal, TSTheme.Spacing.lg)

                        // View Full Profile
                        Button {
                            isLoadingProfile = true
                            Task {
                                talentProfile = await FirebaseService.shared.fetchTalentProfile(uid: app.talentID)
                                isLoadingProfile = false
                                if talentProfile != nil { showTalentDetail = true }
                            }
                        } label: {
                            HStack {
                                if isLoadingProfile {
                                    ProgressView().tint(TSTheme.accent)
                                } else {
                                    Image(systemName: "person.crop.rectangle")
                                    Text(lz("view_full_profile"))
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                        .padding(.horizontal, TSTheme.Spacing.lg)

                        Spacer().frame(height: 40)
                    }
                }
            }
            .navigationTitle(lz("application_detail"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }
                }
            }
            .sheet(isPresented: $showTalentDetail) {
                if let profile = talentProfile {
                    TalentDetailView(talent: profile, isShortlisted: false, onToggleShortlist: {})
                        .environmentObject(PaymentService.shared)
                        .environmentObject(authVM)
                }
            }
        }
    }
}

// MARK: - Talent My Applications View

struct TalentMyApplicationsView: View {
    let talentID: String
    @StateObject private var appService = ApplicationService.shared
    @StateObject private var castingVM = CastingCallsViewModel()

    var apps: [CastingApplication] { appService.applications(byTalent: talentID) }

    /// Resolve live CastingCall from CastingCallsViewModel
    private func liveCall(for app: CastingApplication) -> CastingCall? {
        castingVM.calls.first(where: { $0.id == app.castingCallID })
    }

    /// Live title with fallback to snapshot
    private func liveTitle(for app: CastingApplication) -> String {
        liveCall(for: app)?.title ?? app.castingCallTitle
    }

    /// Days remaining until deadline; nil if no live call available
    private func daysRemaining(for app: CastingApplication) -> Int? {
        guard let call = liveCall(for: app) else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: call.deadline).day ?? 0
        return days
    }

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()
            if apps.isEmpty {
                VStack(spacing: TSTheme.Spacing.md) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                    Text(lz("no_applications_yet"))
                        .font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: TSTheme.Spacing.md) {
                        ForEach(apps) { app in
                            TalentApplicationCard(
                                app: app,
                                liveCall: liveCall(for: app),
                                liveTitle: liveTitle(for: app),
                                daysRemaining: daysRemaining(for: app)
                            )
                        }
                    }
                    .padding(TSTheme.Spacing.lg)
                }
            }
        }
        .navigationTitle(lz("my_applications"))
        .navigationBarTitleDisplayMode(.large)
        .task {
            appService.startTalentListener(talentID: talentID)
        }
    }
}

// MARK: - Talent Application Rich Card

private struct TalentApplicationCard: View {
    let app: CastingApplication
    let liveCall: CastingCall?
    let liveTitle: String
    let daysRemaining: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            // Top row: title + status badge
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(liveTitle)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                        .lineLimit(2)
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: app.status.icon)
                    Text(app.status.localizedName)
                        .font(TSTheme.Font.micro)
                }
                .foregroundColor(app.status.color)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(app.status.color.opacity(0.12))
                .cornerRadius(TSTheme.Radius.full)
            }

            // Info rows
            VStack(alignment: .leading, spacing: 6) {
                // Show/Project name
                if let call = liveCall {
                    if !call.showTitle.isEmpty {
                        infoChip(icon: "tv", text: call.showTitle)
                    } else if !call.projectTitle.isEmpty {
                        infoChip(icon: "folder", text: call.projectTitle)
                    }
                }

                // Genre badge
                if let call = liveCall {
                    HStack(spacing: 4) {
                        Image(systemName: call.realityGenre.icon)
                            .font(.system(size: 9))
                        Text(call.realityGenre.shortName)
                            .font(TSTheme.Font.micro)
                    }
                    .foregroundColor(call.realityGenre.color)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(call.realityGenre.color.opacity(0.12))
                    .cornerRadius(TSTheme.Radius.full)
                }

                // Producer + date row
                HStack(spacing: TSTheme.Spacing.md) {
                    HStack(spacing: 4) {
                        Image(systemName: "person.crop.square")
                            .font(.system(size: 10))
                            .foregroundColor(TSTheme.textTertiary)
                        Text(app.producerName)
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                    Spacer()
                    Text(app.appliedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(TSTheme.Font.micro)
                        .foregroundColor(TSTheme.textTertiary)
                }

                // Deadline row
                if let days = daysRemaining {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.system(size: 10))
                        Text(deadlineText(days: days))
                            .font(TSTheme.Font.micro)
                    }
                    .foregroundColor(deadlineColor(days: days))
                }
            }
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(
            RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(TSTheme.border, lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private func infoChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundColor(TSTheme.accent)
            Text(text)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textPrimary)
                .lineLimit(1)
        }
    }

    private func deadlineText(days: Int) -> String {
        if days < 0 { return lz("expired") }
        if days == 0 { return lz("deadline_today") }
        if days == 1 { return lz("day_left") }
        return String(format: lz("days_left"), days)
    }

    private func deadlineColor(days: Int) -> Color {
        if days < 0 { return TSTheme.danger }
        if days <= 3 { return TSTheme.warning }
        return TSTheme.textTertiary
    }
}
