// MARK: - Flow Layout (Producer Profile)
struct FlowLayoutProducer: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = computeRows(proposal: proposal, subviews: subviews)
        let height = rows.map { row in row.map { subviews[$0].sizeThatFits(.unspecified).height }.max() ?? 0 }.reduce(0) { $0 + $1 + spacing } - spacing
        return CGSize(width: proposal.width ?? 0, height: max(height, 0))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = computeRows(proposal: ProposedViewSize(width: bounds.width, height: nil), subviews: subviews)
        var y = bounds.minY
        for row in rows {
            let rowHeight = row.map { subviews[$0].sizeThatFits(.unspecified).height }.max() ?? 0
            var x = bounds.minX
            for idx in row {
                let size = subviews[idx].sizeThatFits(.unspecified)
                subviews[idx].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += rowHeight + spacing
        }
    }
    private func computeRows(proposal: ProposedViewSize, subviews: Subviews) -> [[Int]] {
        var rows: [[Int]] = [[]]
        var x: CGFloat = 0
        let maxW = proposal.width ?? .infinity
        for (i, sv) in subviews.enumerated() {
            let w = sv.sizeThatFits(.unspecified).width
            if x + w > maxW && !rows[rows.count-1].isEmpty { rows.append([]); x = 0 }
            rows[rows.count-1].append(i)
            x += w + spacing
        }
        return rows
    }
}
// ProducerProfileEditView.swift
// TalentSource — Full Producer Profile + Edit

import SwiftUI
import PhotosUI
import FirebaseAuth

// MARK: - Producer Profile Full View (tappable from anywhere)
struct ProducerPublicProfileView: View {
    let producer: ProducerProfile
    var showMessageButton: Bool = false
    var onMessageSent: ((String) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @StateObject private var messagingVM = MessagingViewModel.shared
    @EnvironmentObject var authVM: AuthViewModel
    @State private var chatConversation: Conversation? = nil
    @State private var showChat = false
    @State private var isStartingChat = false
    @State private var didSendMessage = false

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Header
                        VStack(spacing: TSTheme.Spacing.md) {
                            ZStack {
                                Circle().fill(TSTheme.surfaceSecondary).frame(width: 90, height: 90)
                                if let urlStr = producer.profilePhotoURL,
                                   let url = URL(string: urlStr), url.isSafe {
                                    AsyncImage(url: url) { phase in
                                        if case .success(let img) = phase {
                                            img.resizable().scaledToFill()
                                                .frame(width: 90, height: 90).clipShape(Circle())
                                        } else {
                                            Image(systemName: "person.fill")
                                                .font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                                        }
                                    }
                                } else {
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                                }
                            }
                            VStack(spacing: 4) {
                                Text(producer.fullName.isEmpty ? producer.company : producer.fullName)
                                    .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                                if !producer.title.isEmpty {
                                    Text(producer.title).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                                }
                                if !producer.company.isEmpty && !producer.fullName.isEmpty {
                                    Text(producer.company).font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                                }
                            }
                        }.padding(.top, TSTheme.Spacing.xl)

                        // Send Message button (talent → producer)
                        if showMessageButton {
                            Button {
                                isStartingChat = true
                                Task {
                                    guard let talentID = FirebaseService.shared.currentUserID else { return }
                                    let talent = ProfileStore.shared.talentProfile
                                    let initials = String(talent.fullName.split(separator: " ").compactMap(\.first).map(String.init).joined().prefix(2))

                                    let convoId = await messagingVM.startConversation(
                                        talentId: talentID,
                                        talentName: talent.fullName,
                                        talentInitials: initials,
                                        talentFameTier: talent.fameTier,
                                        talentPhotoURL: talent.profilePhotoURL,
                                        producerId: producer.id,
                                        producerName: producer.fullName,
                                        producerPhotoURL: producer.profilePhotoURL,
                                        currentUserType: .talent
                                    )
                                    if let convo = messagingVM.conversations.first(where: { $0.id == convoId }) {
                                        chatConversation = convo
                                    }
                                    isStartingChat = false
                                    if chatConversation != nil { showChat = true }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    if isStartingChat {
                                        ProgressView().tint(.white)
                                    } else {
                                        Image(systemName: "envelope.fill")
                                        Text(lz("send_message"))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(GlowButtonStyle())
                            .disabled(isStartingChat)
                            .padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        if !producer.bio.isEmpty {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("section_about")).sectionHeader()
                                Text(producer.bio).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                            }.padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        // Currently Working On banner (first active project)
                        if let current = producer.activeProjects.first {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                HStack(spacing: 6) {
                                    Image(systemName: "bolt.fill")
                                        .font(.system(size: 10, weight: .black))
                                        .foregroundColor(TSTheme.accent)
                                    Text("CURRENTLY WORKING ON")
                                        .font(.system(size: 10, weight: .black))
                                        .foregroundColor(TSTheme.accent)
                                        .kerning(1)
                                }

                                HStack(spacing: TSTheme.Spacing.md) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(TSTheme.accent.opacity(0.12))
                                            .frame(width: 48, height: 48)
                                        Image(systemName: current.type.icon)
                                            .font(.system(size: 22))
                                            .foregroundColor(TSTheme.accent)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(current.title)
                                            .font(TSTheme.Font.headline)
                                            .foregroundColor(TSTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(current.role.isEmpty ? current.type.rawValue : "\(current.role) · \(current.type.rawValue)")
                                            .font(TSTheme.Font.caption)
                                            .foregroundColor(TSTheme.textSecondary)
                                        if !current.description.isEmpty {
                                            Text(current.description)
                                                .font(TSTheme.Font.micro)
                                                .foregroundColor(TSTheme.textTertiary)
                                                .lineLimit(2)
                                        }
                                    }
                                    Spacer()
                                    Text(String(current.year))
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(TSTheme.accent)
                                }
                                .padding(TSTheme.Spacing.lg)
                                .background(
                                    ZStack {
                                        TSTheme.surfacePrimary
                                        LinearGradient(
                                            colors: [TSTheme.accent.opacity(0.06), .clear],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    }
                                )
                                .cornerRadius(TSTheme.Radius.lg)
                                .overlay(
                                    RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                                        .stroke(TSTheme.accent.opacity(0.25), lineWidth: 1)
                                )
                            }
                            .padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        // Other active projects (rest of list, skip first)
                        if producer.activeProjects.count > 1 {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("active_projects")).sectionHeader()
                                ForEach(producer.activeProjects.dropFirst()) { p in projectCard(p) }
                            }.padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        if !producer.completedProjects.isEmpty {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("filmography")).sectionHeader()
                                ForEach(producer.completedProjects) { p in projectCard(p) }
                            }.padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        Spacer().frame(height: 40)
                    }
                }
            }
            .navigationTitle(lz("producer_profile")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").foregroundColor(TSTheme.textTertiary) } } }
            .sheet(isPresented: $showChat, onDismiss: {
                // Track that a message was sent if there are messages in the conversation
                if !messagingVM.currentMessages.isEmpty {
                    didSendMessage = true
                }
            }) {
                if let convo = chatConversation {
                    NavigationStack {
                        ChatDetailView(conversation: convo, vm: messagingVM)
                            .toolbar {
                                ToolbarItem(placement: .topBarLeading) {
                                    Button { showChat = false } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(TSTheme.textTertiary)
                                            .font(.system(size: 20))
                                    }
                                }
                            }
                    }
                    .environmentObject(messagingVM)
                    .environmentObject(authVM)
                }
            }
            .onDisappear {
                if didSendMessage {
                    onMessageSent?(producer.fullName)
                }
            }
        }
    }

    @ViewBuilder
    private func projectCard(_ project: ProducerProject) -> some View {
        HStack(alignment: .top, spacing: TSTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(project.title).font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary)
                Text("\(project.role) · \(project.type.rawValue)").font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                if !project.description.isEmpty {
                    Text(project.description).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary).lineLimit(2)
                }
            }
            Spacer()
            Text(String(project.year)).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
    }
}

// MARK: - My Producer Profile Tab View
struct ProducerProfileView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @State private var showEdit = false
    @State private var profile = ProducerProfile.empty
    @State private var photoItem: PhotosPickerItem?
    @State private var profileUIImage: UIImage?
    @State private var isAdminSession = AdminService.shared.isAdminSession
    @State private var isLoadingProfile = true

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Photo + header
                        VStack(spacing: TSTheme.Spacing.md) {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                ZStack(alignment: .bottomTrailing) {
                                    ZStack {
                                        Circle()
                                            .fill(TSTheme.surfaceSecondary)
                                            .frame(width: 100, height: 100)
                                        if let img = profileUIImage {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 100, height: 100)
                                                .clipShape(Circle())
                                        } else if let urlStr = profile.profilePhotoURL,
                                                  let url = URL(string: urlStr), url.isSafe {
                                            AsyncImage(url: url) { phase in
                                                if case .success(let img) = phase {
                                                    img.resizable().scaledToFill()
                                                        .frame(width: 100, height: 100).clipShape(Circle())
                                                } else {
                                                    Image(systemName: "person.fill")
                                                        .font(.system(size: 44)).foregroundColor(TSTheme.textTertiary)
                                                }
                                            }
                                        } else {
                                            Image(systemName: "person.fill")
                                                .font(.system(size: 44)).foregroundColor(TSTheme.textTertiary)
                                        }
                                    }
                                    Circle().fill(TSTheme.accent).frame(width: 28, height: 28)
                                        .overlay(Image(systemName: "camera.fill").font(.system(size: 12)).foregroundColor(.white))
                                }
                            }
                            .onChange(of: photoItem) { _, item in
                                Task {
                                    guard let item else { return }
                                    if let data = try? await item.loadTransferable(type: Data.self),
                                       let uiImg = UIImage(data: data) {
                                        profileUIImage = uiImg
                                        // Upload immediately — producer saves inline
                                        guard let uid = FirebaseService.shared.currentUserID else {
                                            print("⚠️ Producer photo upload: no authenticated user")
                                            return
                                        }
                                        do {
                                            let url = try await MediaUploadService.shared.uploadProfilePhoto(
                                                userId: uid, image: uiImg
                                            )
                                            profile.profilePhotoURL = url
                                        } catch {
                                            print("⚠️ Producer photo upload: \(error.localizedDescription)")
                                            profile.profilePhotoURL = nil
                                        }
                                    }
                                }
                            }
                            VStack(spacing: 4) {
                                Text(profile.fullName.isEmpty ? (profile.company.isEmpty ? "Your Name" : profile.company) : profile.fullName)
                                    .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                                if !profile.title.isEmpty {
                                    Text(profile.title).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                                }
                                if !profile.company.isEmpty {
                                    Text(profile.company).font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                                }
                            }
                        }.padding(.top, TSTheme.Spacing.xl)

                        // Quick stats
                        HStack(spacing: 0) {
                            statItem("\(profile.completedProjects.count)", label: "Projects")
                            Divider().frame(height: 30)
                            statItem("\(profile.activeProjects.count)", label: "Active")
                            Divider().frame(height: 30)
                            statItem(isAdminSession ? "Admin" : (profile.isPremium ? "Pro" : "Free"), label: "Plan")
                        }
                        .padding(TSTheme.Spacing.lg)
                        .background(TSTheme.surfacePrimary)
                        .cornerRadius(TSTheme.Radius.lg)
                        .padding(.horizontal, TSTheme.Spacing.xl)

                        // Location
                        if !profile.location.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(TSTheme.accent)
                                Text(profile.location)
                                    .font(TSTheme.Font.body)
                                    .foregroundColor(TSTheme.textSecondary)
                            }.padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        if !profile.bio.isEmpty {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("section_about")).sectionHeader()
                                Text(profile.bio).font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                            }.padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        // ── Currently Working On ────────────────────────────
                        if let current = profile.activeProjects.first {
                            currentProjectBanner(current)
                        }

                        // Genre Specialties
                        if !profile.genreSpecialties.isEmpty {
                            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                                Text(lz("genre_specialties")).sectionHeader()
                                FlowLayoutProducer(spacing: 8) {
                                    ForEach(profile.genreSpecialties) { genre in
                                        HStack(spacing: 4) {
                                            Image(systemName: genre.icon).font(.system(size: 11))
                                            Text(genre.shortName).font(.system(size: 12, weight: .medium))
                                        }
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(genre.color.opacity(0.15))
                                        .foregroundColor(genre.color)
                                        .cornerRadius(TSTheme.Radius.full)
                                        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.full)
                                            .stroke(genre.color.opacity(0.4), lineWidth: 1))
                                    }
                                }
                            }
                            .padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        // Banner already shown above; show full list with header only if 2+
                        if profile.activeProjects.count > 1 {
                            projectSection("ACTIVE PROJECTS", projects: Array(profile.activeProjects.dropFirst()))
                        }

                        if !profile.completedProjects.isEmpty {
                            projectSection("FILMOGRAPHY", projects: profile.completedProjects)
                        }

                        // Analytics charts
                        ProducerAnalyticsSection()
                            .padding(.horizontal, TSTheme.Spacing.xl)

                        // Shortlisted talents
                        ShortlistProfileSection()

                        // Sign out
                        Button(lz("sign_out")) { authVM.signOut() }
                            .buttonStyle(SecondaryButtonStyle())
                            .padding(.horizontal, TSTheme.Spacing.xl)

                        Spacer().frame(height: 40)
                    }
                }
            }
            .navigationTitle(lz("my_profile")).navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showEdit = true } label: {
                        Image(systemName: "pencil")
                            .foregroundColor(TSTheme.accent)
                    }
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            ProducerProfileEditSheet(profile: $profile)
        }
        .task {
            if let loaded = await FirebaseService.shared.fetchProducerProfile() {
                profile = loaded
            }
            isLoadingProfile = false
            if let uid = FirebaseService.shared.currentUserID {
                await AnalyticsService.shared.fetchMetrics(for: uid)
            }
        }
    }

    // ── Currently Working On banner ───────────────────────────────────────────
    @ViewBuilder
    private func currentProjectBanner(_ project: ProducerProject) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 10, weight: .black))
                    .foregroundColor(TSTheme.accent)
                Text("CURRENTLY WORKING ON")
                    .font(.system(size: 10, weight: .black))
                    .foregroundColor(TSTheme.accent)
                    .kerning(1)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)

            HStack(spacing: TSTheme.Spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(TSTheme.accent.opacity(0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: project.type.icon)
                        .font(.system(size: 22))
                        .foregroundColor(TSTheme.accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(project.title)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                        .lineLimit(1)
                    Text(project.role.isEmpty ? project.type.rawValue : "\(project.role) · \(project.type.rawValue)")
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                    if !project.description.isEmpty {
                        Text(project.description)
                            .font(TSTheme.Font.micro)
                            .foregroundColor(TSTheme.textTertiary)
                            .lineLimit(2)
                    }
                }
                Spacer()

                VStack(spacing: 3) {
                    Text(String(project.year))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(TSTheme.accent)
                    Text("\(project.year)")
                        .font(TSTheme.Font.micro)
                        .foregroundColor(.clear)  // spacer
                }
            }
            .padding(TSTheme.Spacing.lg)
            .background(
                ZStack {
                    TSTheme.surfacePrimary
                    LinearGradient(
                        colors: [TSTheme.accent.opacity(0.06), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            )
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(
                RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                    .stroke(TSTheme.accent.opacity(0.25), lineWidth: 1)
            )
            .padding(.horizontal, TSTheme.Spacing.xl)
        }
    }

    @ViewBuilder
    private func statItem(_ value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(TSTheme.Font.title2).fontWeight(.bold).foregroundColor(TSTheme.textPrimary)
            Text(label).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
        }.frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func projectSection(_ title: String, projects: [ProducerProject]) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Text(title).sectionHeader().padding(.horizontal, TSTheme.Spacing.xl)
            VStack(spacing: TSTheme.Spacing.sm) {
                ForEach(projects) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.title).font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary)
                            Text("\(p.role) · \(p.type.rawValue)").font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                        }
                        Spacer()
                        Text(String(p.year)).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                }
            }.padding(.horizontal, TSTheme.Spacing.xl)
        }
    }
}

// MARK: - Edit Sheet
struct ProducerProfileEditSheet: View {
    @Binding var profile: ProducerProfile
    @Environment(\.dismiss) private var dismiss
    @State private var pending: ProducerProfile
    @State private var showAddProject  = false
    @State private var editingActive   = true
    @State private var editPhotoItem: PhotosPickerItem? = nil
    @State private var editPhotoImage: UIImage? = nil
    @State private var isSaving        = false

    init(profile: Binding<ProducerProfile>) {
        self._profile = profile
        self._pending = State(initialValue: profile.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Photo
                        VStack(spacing: TSTheme.Spacing.md) {
                            PhotosPicker(selection: $editPhotoItem, matching: .images) {
                                ZStack(alignment: .bottomTrailing) {
                                    ZStack {
                                        Circle().fill(TSTheme.surfaceSecondary).frame(width: 90, height: 90)
                                        if let img = editPhotoImage {
                                            Image(uiImage: img)
                                                .resizable().scaledToFill()
                                                .frame(width: 90, height: 90).clipShape(Circle())
                                        } else if let urlStr = pending.profilePhotoURL,
                                                  let url = URL(string: urlStr), url.isSafe {
                                            AsyncImage(url: url) { phase in
                                                if case .success(let im) = phase {
                                                    im.resizable().scaledToFill()
                                                        .frame(width: 90, height: 90).clipShape(Circle())
                                                } else {
                                                    Image(systemName: "person.fill")
                                                        .font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                                                }
                                            }
                                        } else {
                                            Image(systemName: "person.fill")
                                                .font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                                        }
                                    }
                                    Circle().fill(TSTheme.accent).frame(width: 28, height: 28)
                                        .overlay(Image(systemName: "camera.fill").font(.system(size: 12)).foregroundColor(.white))
                                }
                            }
                            .onChange(of: editPhotoItem) { _, item in
                                Task {
                                    guard let item else { return }
                                    if let data = try? await item.loadTransferable(type: Data.self),
                                       let uiImg = UIImage(data: data) {
                                        editPhotoImage = uiImg
                                        pending.profilePhotoURL = nil  // cleared until Save
                                    }
                                }
                            }
                            Text(lz("tap_change_photo")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                        }

                        formSection(lz("section_personal_info")) {
                            editField("First Name", text: $pending.firstName)
                            editField("Last Name", text: $pending.lastName)
                            // Age
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Age")
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textTertiary)
                                TextField("Age", value: $pending.age, format: .number)
                                    .keyboardType(.numberPad)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(TSTheme.surfacePrimary)
                                    .cornerRadius(TSTheme.Radius.md)
                                    .foregroundColor(TSTheme.textPrimary)
                            }
                            // Email — değiştirilemez, hesap emaili
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Email")
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textTertiary)
                                HStack {
                                    Text(pending.email.isEmpty ? (Auth.auth().currentUser?.email ?? "") : pending.email)
                                        .font(TSTheme.Font.body)
                                        .foregroundColor(TSTheme.textSecondary)
                                    Spacer()
                                    Image(systemName: "lock.fill")
                                        .font(.caption)
                                        .foregroundColor(TSTheme.textTertiary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(TSTheme.surfacePrimary.opacity(0.5))
                                .cornerRadius(TSTheme.Radius.md)
                            }
                            editField("Location", text: $pending.location, placeholder: lz("city_country"))
                        }

                        formSection(lz("section_professional")) {
                            editField("Job Title", text: $pending.title, placeholder: lz("producer_title_placeholder"))
                            editField("Company / Studio", text: $pending.company)
                            editField("Website", text: $pending.website, keyboard: .URL)
                            editField("Instagram", text: $pending.instagramHandle, placeholder: lz("instagram_handle"))
                            editField("LinkedIn", text: $pending.linkedInURL, keyboard: .URL)
                            editField("IMDb Link", text: $pending.imdbLink, keyboard: .URL)
                        }

                        formSection("BIO") {
                            ZStack(alignment: .topLeading) {
                                if pending.bio.isEmpty {
                                    Text(lz("tell_about_yourself_short")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary).padding(8)
                                }
                                TextEditor(text: $pending.bio).foregroundColor(TSTheme.textPrimary).frame(height: 120).padding(4)
                            }
                            .background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
                        }

                        // Genre Specialties
                        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                            Text(lz("genre_specialties")).sectionHeader()
                            Text(lz("select_genres"))
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.textTertiary)

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: TSTheme.Spacing.sm) {
                                ForEach(RealityShowGenre.allCases) { genre in
                                    let selected = pending.genreSpecialties.contains(genre)
                                    Button {
                                        if selected {
                                            pending.genreSpecialties.removeAll { $0 == genre }
                                        } else {
                                            pending.genreSpecialties.append(genre)
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: genre.icon)
                                                .font(.system(size: 13))
                                            Text(genre.shortName)
                                                .font(.system(size: 13, weight: .medium))
                                                .lineLimit(1)
                                            Spacer()
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11, weight: .bold))
                                            }
                                        }
                                        .padding(.horizontal, 12).padding(.vertical, 10)
                                        .background(selected ? TSTheme.accent.opacity(0.15) : TSTheme.surfacePrimary)
                                        .foregroundColor(selected ? TSTheme.accent : TSTheme.textSecondary)
                                        .cornerRadius(TSTheme.Radius.md)
                                        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                            .stroke(selected ? TSTheme.accent : TSTheme.border, lineWidth: selected ? 1.5 : 0.5))
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, TSTheme.Spacing.xl)

                        // Active Projects
                        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                            HStack {
                                Text(lz("active_projects")).sectionHeader()
                                Spacer()
                                Button {
                                    editingActive = true; showAddProject = true
                                } label: {
                                    Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent)
                                }
                            }.padding(.horizontal, TSTheme.Spacing.xl)

                            if pending.activeProjects.isEmpty {
                                Text(lz("no_active_projects")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                                    .frame(maxWidth: .infinity).padding().background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
                                    .padding(.horizontal, TSTheme.Spacing.xl)
                            } else {
                                ForEach(pending.activeProjects) { p in
                                    projectRow(p, isActive: true)
                                }
                            }
                        }

                        // Completed Projects
                        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                            HStack {
                                Text(lz("filmography")).sectionHeader()
                                Spacer()
                                Button {
                                    editingActive = false; showAddProject = true
                                } label: {
                                    Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent)
                                }
                            }.padding(.horizontal, TSTheme.Spacing.xl)

                            if pending.completedProjects.isEmpty {
                                Text(lz("no_completed_projects")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                                    .frame(maxWidth: .infinity).padding().background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
                                    .padding(.horizontal, TSTheme.Spacing.xl)
                            } else {
                                ForEach(pending.completedProjects) { p in
                                    projectRow(p, isActive: false)
                                }
                            }
                        }

                        Spacer().frame(height: 40)
                    }.padding(.vertical, TSTheme.Spacing.xl)
                }
            }
            .navigationTitle(lz("profile")).navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(TSTheme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            isSaving = true
                            var updated = pending
                            if let img = editPhotoImage {
                                guard let uid = FirebaseService.shared.currentUserID else {
                                    isSaving = false
                                    return
                                }
                                do {
                                    let url = try await MediaUploadService.shared.uploadProfilePhoto(
                                        userId: "producer_\(uid)", image: img
                                    )
                                    updated.profilePhotoURL = url
                                } catch {
                                    print("⚠️ Producer edit photo: \(error.localizedDescription)")
                                }
                            }
                            try? await FirebaseService.shared.saveProducerProfile(updated)
                            profile = updated
                            isSaving = false
                            dismiss()
                        }
                    } label: {
                        if isSaving {
                            ProgressView().tint(TSTheme.accent)
                        } else {
                            Text("Save").foregroundColor(TSTheme.accent).fontWeight(.semibold)
                        }
                    }
                    .disabled(isSaving)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                        .foregroundColor(TSTheme.accent).fontWeight(.semibold)
                }
            }
        }
        .sheet(isPresented: $showAddProject) {
            AddProjectSheet(isActive: editingActive) { project in
                if editingActive { pending.activeProjects.append(project) }
                else { pending.completedProjects.append(project) }
            }
        }
    }

    @ViewBuilder
    private func formSection<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            Text(title).sectionHeader()
            VStack(spacing: TSTheme.Spacing.md) { content() }
                .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
        }.padding(.horizontal, TSTheme.Spacing.xl)
    }

    @ViewBuilder
    private func editField(_ label: String, text: Binding<String>, placeholder: String? = nil, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            TextField(placeholder ?? label, text: text)
                .foregroundColor(TSTheme.textPrimary).keyboardType(keyboard)
                .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
        }
    }

    @ViewBuilder
    private func projectRow(_ project: ProducerProject, isActive: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(project.title).font(TSTheme.Font.callout).foregroundColor(TSTheme.textPrimary)
                Text("\(project.role) · \(project.type.rawValue)").font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
            }
            Spacer()
            Text(String(project.year)).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            Button {
                if isActive { pending.activeProjects.removeAll { $0.id == project.id } }
                else { pending.completedProjects.removeAll { $0.id == project.id } }
            } label: {
                Image(systemName: "minus.circle.fill").foregroundColor(TSTheme.danger)
            }
        }
        .padding(TSTheme.Spacing.md).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.md)
        .padding(.horizontal, TSTheme.Spacing.xl)
    }
}

// MARK: - Add Project Sheet
struct AddProjectSheet: View {
    let isActive: Bool
    let onAdd: (ProducerProject) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var role = ""
    @State private var type: ProjectType = .film
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var description = ""

    var body: some View {
        NavigationStack {
            ZStack { TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: TSTheme.Spacing.xl) {

                        // Preview badge
                        if isActive {
                            HStack(spacing: 8) {
                                Image(systemName: "bolt.fill").foregroundColor(TSTheme.accent)
                                    .font(.system(size: 13))
                                Text("Active projects appear as a \"Currently Working On\" banner on your profile")
                                    .font(TSTheme.Font.caption)
                                    .foregroundColor(TSTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(TSTheme.Spacing.md)
                            .background(TSTheme.accent.opacity(0.06))
                            .cornerRadius(TSTheme.Radius.md)
                            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                .stroke(TSTheme.accent.opacity(0.2), lineWidth: 1))
                            .padding(.horizontal, TSTheme.Spacing.xl)
                        }

                        VStack(spacing: TSTheme.Spacing.md) {
                            fieldRow("Project Title", text: $title, placeholder: "e.g. Wild Frontiers Season 3")
                            fieldRow("Your Role", text: $role, placeholder: lz("producer_title_placeholder"))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(lz("type_label")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                Picker("", selection: $type) { ForEach(ProjectType.allCases) { t in Text(t.rawValue).tag(t) } }
                                    .pickerStyle(.menu).tint(TSTheme.accent)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(lz("year")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                Stepper("\(year)", value: $year, in: 1990...2030)
                                    .foregroundColor(TSTheme.textPrimary)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Short Description (Optional)")
                                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: TSTheme.Radius.sm)
                                        .fill(TSTheme.surfaceSecondary)
                                    if description.isEmpty {
                                        Text("e.g. A survival competition series for Netflix...")
                                            .foregroundColor(TSTheme.textTertiary)
                                            .font(TSTheme.Font.body)
                                            .padding(TSTheme.Spacing.sm)
                                    }
                                    TextEditor(text: $description)
                                        .foregroundColor(TSTheme.textPrimary)
                                        .frame(minHeight: 70)
                                        .padding(4)
                                        .scrollContentBackground(.hidden)
                                        .background(.clear)
                                }
                                .frame(minHeight: 80)
                            }
                        }
                        .padding(TSTheme.Spacing.lg).background(TSTheme.surfacePrimary).cornerRadius(TSTheme.Radius.lg)
                        .padding(.horizontal, TSTheme.Spacing.xl)

                        Button {
                            let p = ProducerProject(
                                id: UUID().uuidString,
                                title: title,
                                type: type,
                                role: role,
                                year: year,
                                description: description,
                                isActive: isActive
                            )
                            onAdd(p); dismiss()
                        } label: {
                            Text(lz("add_project")).frame(maxWidth: .infinity)
                        }.buttonStyle(GlowButtonStyle())
                        .disabled(title.isEmpty || role.isEmpty)
                        .padding(.horizontal, TSTheme.Spacing.xl)
                    }.padding(.vertical, TSTheme.Spacing.xl)
                }
            }
            .navigationTitle(isActive ? "Add Active Project" : "Add to Filmography").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "xmark").foregroundColor(TSTheme.textSecondary) } } }
        }
    }

    @ViewBuilder
    private func fieldRow(_ label: String, text: Binding<String>, placeholder: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
            TextField(placeholder ?? label, text: text).foregroundColor(TSTheme.textPrimary)
                .padding(TSTheme.Spacing.sm).background(TSTheme.surfaceSecondary).cornerRadius(TSTheme.Radius.sm)
        }
    }
}

// MARK: - Mock
extension ProducerProfile {
    /// Firestore'dan yüklenmeden önce gösterilecek boş profil
    static let empty = ProducerProfile()

    static let mock: ProducerProfile = {
        var p = ProducerProfile()
        p.firstName = "Ali"; p.lastName = "Budak"
        p.title = "Executive Producer"; p.company = "TalentSource Films"
        p.location = "Los Angeles, CA"
        p.bio = "Award-winning producer with 15+ years in the industry. Specializing in reality television and feature films."
        p.genreSpecialties = [.adventure, .socialExp, .talentComp]
        p.activeProjects = [ProducerProject(title: "Wild Frontiers S2", type: .realityShow, role: "Executive Producer", year: 2025, isActive: true)]
        p.completedProjects = [ProducerProject(title: "The Last Signal", type: .film, role: "Producer", year: 2023)]
        return p
    }()
}


// MARK: - Shortlist Profile Section (embedded in producer profile)
struct ShortlistProfileSection: View {
    @EnvironmentObject private var discoveryVM: DiscoveryViewModel
    @State private var selectedTalent: TalentProfile?

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            HStack {
                Text(lz("section_my_shortlist")).sectionHeader()
                Spacer()
                Text("\(discoveryVM.shortlistedTalents.count)")
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(TSTheme.accent.opacity(0.12))
                    .cornerRadius(TSTheme.Radius.full)
            }
            .padding(.horizontal, TSTheme.Spacing.xl)

            if discoveryVM.shortlistedTalents.isEmpty {
                HStack(spacing: TSTheme.Spacing.md) {
                    Image(systemName: "heart.slash").foregroundColor(TSTheme.textTertiary)
                    Text(lz("no_shortlisted_yet"))
                        .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                }
                .padding(TSTheme.Spacing.lg)
                .frame(maxWidth: .infinity)
                .background(TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.md)
                .padding(.horizontal, TSTheme.Spacing.xl)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TSTheme.Spacing.md) {
                        ForEach(discoveryVM.shortlistedTalents) { talent in
                            Button { selectedTalent = talent } label: {
                                VStack(spacing: 8) {
                                    ZStack {
                                        Circle()
                                            .fill(talent.preferredGenres.first?.color.opacity(0.2) ?? TSTheme.surfaceSecondary)
                                            .frame(width: 60, height: 60)
                                        Text(talent.avatarInitials)
                                            .font(.system(size: 20, weight: .bold))
                                            .foregroundColor(talent.preferredGenres.first?.color ?? TSTheme.accent)
                                    }
                                    Text(talent.firstName)
                                        .font(TSTheme.Font.caption)
                                        .foregroundColor(TSTheme.textPrimary)
                                        .lineLimit(1)
                                    if let genre = talent.preferredGenres.first {
                                        Text(genre.shortName)
                                            .font(TSTheme.Font.micro)
                                            .foregroundColor(genre.color)
                                    }
                                }
                                .frame(width: 80)
                            }
                        }
                    }
                    .padding(.horizontal, TSTheme.Spacing.xl)
                    .padding(.vertical, TSTheme.Spacing.sm)
                }
            }
        }
        .sheet(item: $selectedTalent) { talent in
            TalentDetailView(
                talent: talent,
                isShortlisted: discoveryVM.shortlistedIDs.contains(talent.id),
                onToggleShortlist: { discoveryVM.toggleShortlist(for: talent) }
            )
        }
    }
}
