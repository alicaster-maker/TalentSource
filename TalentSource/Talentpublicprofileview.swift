// TalentPublicProfileView.swift
// TalentSource — A talent viewing another talent's public profile

import SwiftUI

struct TalentPublicProfileView: View {
    let talent: TalentProfile
    let currentTalent: TalentProfile

    @EnvironmentObject private var followService: FollowService
    @EnvironmentObject private var messagingVM: MessagingViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showMessageSheet = false
    @State private var canDM: Bool = false

    private var followStatus: FollowStatus {
        followService.status(for: talent.id)
    }

    private var isSelf: Bool { talent.id == currentTalent.id }
    private var isMutual: Bool { followStatus == .mutual }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        // Hero
                        heroHeader
                        // Follow / Message butonları — kendi profilinde gösterme
                        if !isSelf {
                            actionButtons
                                .padding(.horizontal, TSTheme.Spacing.xl)
                                .padding(.top, TSTheme.Spacing.lg)
                        }
                        // Stats bar
                        followStatsBar
                            .padding(.horizontal, TSTheme.Spacing.xl)
                            .padding(.top, TSTheme.Spacing.md)
                        // İçerik
                        content
                            .padding(.top, TSTheme.Spacing.xl)
                        Spacer().frame(height: 60)
                    }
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
        .sheet(isPresented: $showMessageSheet) {
            TalentToTalentMessageSheet(
                recipient: talent,
                sender: currentTalent
            )
            .environmentObject(messagingVM)
        }
    }

    // MARK: - Hero

    private var heroHeader: some View {
        VStack(spacing: 12) {
            // Arka plan gradient
            ZStack {
                Rectangle()
                    .fill(LinearGradient(
                        colors: [talent.fameTier.color.opacity(0.3), TSTheme.background],
                        startPoint: .top, endPoint: .bottom))
                    .frame(height: 120)
            }

            // Avatar — mutual değilse fotoğraf gizli
            ZStack {
                Circle()
                    .fill(talent.fameTier.color.opacity(0.2))
                    .frame(width: 90, height: 90)
                    .overlay(Circle().stroke(talent.fameTier.color.opacity(0.5), lineWidth: 2))

                if isMutual, let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                                .frame(width: 90, height: 90).clipShape(Circle())
                        default:
                            initialsView
                        }
                    }
                } else {
                    initialsView
                }
            }
            .offset(y: -50)
            .padding(.bottom, -50)

            // İsim ve şehir
            VStack(spacing: 4) {
                Text(talent.fullName)
                    .font(TSTheme.Font.title2)
                    .foregroundColor(TSTheme.textPrimary)
                    .multilineTextAlignment(.center)
                if let stageName = talent.stageName, !stageName.isEmpty {
                    Text("\(stageName)")
                        .font(TSTheme.Font.callout)
                        .foregroundColor(TSTheme.accent)
                        .italic()
                }
                if !talent.cityOfResidence.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(TSTheme.accent)
                        Text(talent.cityOfResidence + (talent.stateOrCountry.isEmpty ? "" : ", \(talent.stateOrCountry)"))
                            .font(TSTheme.Font.caption)
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
    }

    private var initialsView: some View {
        Text(talent.avatarInitials)
            .font(.system(size: 28, weight: .bold))
            .foregroundColor(talent.fameTier.color)
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        HStack(spacing: TSTheme.Spacing.md) {
            // Follow butonu
            Button {
                switch followStatus {
                case .none:
                    followService.sendRequest(to: talent, from: currentTalent)
                case .pending:
                    followService.cancelRequest(to: talent.id)
                case .following, .mutual:
                    followService.unfollow(talent.id)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: followStatusIcon)
                        .font(.system(size: 13, weight: .semibold))
                    Text(followStatusLabel)
                        .font(TSTheme.Font.callout)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(followStatus == .none ? TSTheme.accent : TSTheme.surfacePrimary)
                .foregroundColor(followStatus == .none ? .white : TSTheme.textPrimary)
                .cornerRadius(TSTheme.Radius.md)
                .overlay(
                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                        .stroke(followStatus == .none ? Color.clear : TSTheme.border, lineWidth: 1)
                )
            }

            // Message button (enabled based on DM permissions)
            Button {
                if canDM { showMessageSheet = true }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: canDM ? "bubble.left.fill" : "bubble.left")
                        .font(.system(size: 13, weight: .semibold))
                    Text(lz("messages"))
                        .font(TSTheme.Font.callout)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(canDM ? TSTheme.accent.opacity(0.12) : TSTheme.surfacePrimary)
                .foregroundColor(canDM ? TSTheme.accent : TSTheme.textTertiary)
                .cornerRadius(TSTheme.Radius.md)
                .overlay(
                    RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                        .stroke(canDM ? TSTheme.accent.opacity(0.4) : TSTheme.border, lineWidth: 1)
                )
            }
            .disabled(!canDM)
            .task {
                guard let uid = FirebaseService.shared.currentUserID else { return }
                canDM = messagingVM.canSendDM(senderUID: uid, senderType: .talent, recipientProfile: talent)
            }
        }
    }

    private var followStatusIcon: String {
        switch followStatus {
        case .none:      return "person.badge.plus"
        case .pending:   return "clock"
        case .following: return "checkmark"
        case .mutual:    return "person.2.fill"
        }
    }

    private var followStatusLabel: String {
        switch followStatus {
        case .none:      return "Follow"
        case .pending:   return "Requested"
        case .following: return "Following"
        case .mutual:    return "Mutual"
        }
    }

    // MARK: - Follow Stats

    private var followStatsBar: some View {
        HStack(spacing: 0) {
            statItem("\(talent.profileViews)", label: "Views")
            Divider().frame(height: 28)
            statItem("\(talent.followersCount)", label: "Followers")
            Divider().frame(height: 28)
            statItem("\(talent.followingCount)", label: "Following")
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private func statItem(_ value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(TSTheme.Font.title2).fontWeight(.bold).foregroundColor(TSTheme.textPrimary)
            Text(label).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
        }.frame(maxWidth: .infinity)
    }

    // MARK: - Content (basic info only, no archetype analysis)

    private var content: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.xl) {

            if isMutual {
                // Takipleşince açılan bilgiler
                unlockedContent
            } else {
                // Takipleşmeden önce sadece public bilgi
                lockedContent
            }
        }
        .padding(.horizontal, TSTheme.Spacing.xl)
    }

    private var lockedContent: some View {
        VStack(spacing: TSTheme.Spacing.lg) {
            // Fame tier badge
            HStack {
                Label(talent.fameTier.rawValue, systemImage: talent.fameTier.icon)
                    .font(TSTheme.Font.caption)
                    .foregroundColor(talent.fameTier.color)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(talent.fameTier.color.opacity(0.12))
                    .cornerRadius(TSTheme.Radius.full)
                Spacer()
            }

            // Kilitli içerik bildirimi
            HStack(spacing: TSTheme.Spacing.md) {
                Image(systemName: "lock.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(TSTheme.accent.opacity(0.6))
                VStack(alignment: .leading, spacing: 4) {
                    Text(lz("follow_to_see"))
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    Text(lz("follow_request_desc"))
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textSecondary)
                }
            }
            .padding(TSTheme.Spacing.lg)
            .background(TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
        }
    }

    @ViewBuilder
    private var unlockedContent: some View {
        // Temel bilgiler
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            Text(lz("section_about")).sectionHeader()

            VStack(spacing: TSTheme.Spacing.sm) {
                if !talent.nationality.isEmpty {
                    infoRow(icon: "globe", label: "Nationality", value: talent.nationality)
                }
                if !talent.cityOfResidence.isEmpty {
                    infoRow(icon: "mappin.circle", label: "Based in",
                            value: [talent.cityOfResidence, talent.stateOrCountry].filter { !$0.isEmpty }.joined(separator: ", "))
                }
                if !talent.preferredGenres.isEmpty {
                    infoRow(icon: "tv", label: "Genre",
                            value: talent.preferredGenres.prefix(2).map { $0.shortName }.joined(separator: ", "))
                }
                infoRow(icon: "circle.fill", label: "Status", value: talent.availability.rawValue)
            }
            .padding(TSTheme.Spacing.md)
            .background(TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
        }

        // Projeler (karakter analizi yok)
        if !talent.workHistory.isEmpty {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                Text(lz("projects")).sectionHeader()
                VStack(spacing: TSTheme.Spacing.sm) {
                    ForEach(talent.workHistory.prefix(4)) { work in
                        HStack(spacing: TSTheme.Spacing.md) {
                            Image(systemName: "film.stack")
                                .font(.system(size: 14))
                                .foregroundColor(TSTheme.accent)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(work.showName)
                                    .font(TSTheme.Font.callout)
                                    .foregroundColor(TSTheme.textPrimary)
                                if !work.achievement.isEmpty {
                                    Text(work.achievement)
                                        .font(TSTheme.Font.caption)
                                        .foregroundColor(TSTheme.textSecondary)
                                }
                            }
                            Spacer()
                            Text(String(work.year))
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.textTertiary)
                        }
                        .padding(TSTheme.Spacing.sm)
                    }
                }
                .padding(TSTheme.Spacing.sm)
                .background(TSTheme.surfacePrimary)
                .cornerRadius(TSTheme.Radius.lg)
            }
        }

        // Diller
        if !talent.languages.isEmpty {
            VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
                Text(lz("languages_section")).sectionHeader()
                HStack(spacing: TSTheme.Spacing.sm) {
                    ForEach(talent.languages.prefix(4)) { lang in
                        Text(lang.language.rawValue)
                            .font(TSTheme.Font.micro)
                            .foregroundColor(TSTheme.accent)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(TSTheme.accent.opacity(0.1))
                            .cornerRadius(TSTheme.Radius.full)
                    }
                }
            }
        }
    }

    private func infoRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(TSTheme.accent)
                .frame(width: 18)
            Text(label)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textTertiary)
                .frame(width: 80, alignment: .leading)
            Text(value)
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textPrimary)
            Spacer()
        }
    }
}

// MARK: - Talent to Talent Message Sheet

struct TalentToTalentMessageSheet: View {
    let recipient: TalentProfile
    let sender: TalentProfile

    @EnvironmentObject private var messagingVM: MessagingViewModel
    @State private var text = ""
    @State private var sent = false
    @Environment(\.dismiss) private var dismiss

    private var introTemplates: [String] {
        [
            "Hey \(recipient.firstName), love your work!",
            "Hi \(recipient.firstName)! Would love to connect.",
            "Hey \(recipient.firstName), we have similar genres — let's chat!"
        ]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()
                if sent {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        Spacer()
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundColor(TSTheme.success)
                        Text(lz("message_sent_excl")).font(TSTheme.Font.title).foregroundColor(TSTheme.textPrimary)
                        Spacer()
                        Button("Done") { dismiss() }.buttonStyle(GlowButtonStyle()).padding(.horizontal, TSTheme.Spacing.lg)
                    }
                } else {
                    VStack(spacing: TSTheme.Spacing.xl) {
                        // Recipient info
                        HStack(spacing: TSTheme.Spacing.md) {
                            AvatarCircle(initials: recipient.avatarInitials, tier: recipient.fameTier, size: 48)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(recipient.fullName).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                Text(recipient.fameTier.rawValue).font(TSTheme.Font.caption).foregroundColor(recipient.fameTier.color)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, TSTheme.Spacing.lg)
                        .padding(.top, TSTheme.Spacing.lg)

                        Divider().background(TSTheme.border).padding(.horizontal, TSTheme.Spacing.lg)

                        // Intro message templates
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: TSTheme.Spacing.sm) {
                                ForEach(introTemplates, id: \.self) { template in
                                    Button {
                                        text = template
                                    } label: {
                                        Text(template)
                                            .font(TSTheme.Font.caption)
                                            .foregroundColor(TSTheme.accent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(TSTheme.accent.opacity(0.1))
                                            .cornerRadius(TSTheme.Radius.full)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, TSTheme.Spacing.lg)
                        }

                        TextEditor(text: $text)
                            .foregroundColor(TSTheme.textPrimary)
                            .frame(minHeight: 120)
                            .padding(TSTheme.Spacing.md)
                            .background(TSTheme.surfaceSecondary)
                            .cornerRadius(TSTheme.Radius.md)
                            .padding(.horizontal, TSTheme.Spacing.lg)
                            .scrollContentBackground(.hidden)
                            .overlay(alignment: .topLeading) {
                                if text.isEmpty {
                                    Text(String(format: lz("write_message"), recipient.firstName))
                                        .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                                        .padding(.top, TSTheme.Spacing.md + 8)
                                        .padding(.leading, TSTheme.Spacing.md + 4)
                                        .allowsHitTesting(false)
                                }
                            }
                        Spacer()
                    }
                }
            }
            .navigationTitle(lz("messages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(TSTheme.textSecondary)
                }
                if !sent {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Send") {
                            let msgText = text
                            Task {
                                let convoId = await messagingVM.startTalentConversation(sender: sender, recipient: recipient)
                                guard !convoId.isEmpty,
                                      let convo = messagingVM.conversations.first(where: { $0.id == convoId }) else { return }
                                messagingVM.messageText = msgText
                                messagingVM.sendMessage(in: convo, from: sender.fullName, senderType: .talent)
                                withAnimation { sent = true }
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                dismiss()
                            }
                        }
                        .foregroundColor(text.trimmingCharacters(in: .whitespaces).isEmpty ? TSTheme.textTertiary : TSTheme.accent)
                        .fontWeight(.semibold)
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
