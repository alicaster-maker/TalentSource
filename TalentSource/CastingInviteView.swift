// CastingInviteView.swift
// TalentSource — Invite talent to castings + talent inbox

import SwiftUI
import FirebaseFirestore

// MARK: - Invite Talent Sheet (Producer side)
struct InviteTalentSheet: View {
    let call: CastingCall
    @EnvironmentObject var feedVM: DiscoveryFeedViewModel
    @StateObject private var inviteService = CastingInviteService.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTalentID: String? = nil
    @State private var message = ""
    @State private var isSending = false
    @State private var searchText = ""
    @State private var favoriteTalents: [TalentProfile] = []
    @State private var isLoadingFavorites = true

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Search
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundColor(TSTheme.textTertiary)
                        TextField("Search saved talent...", text: $searchText)
                            .font(TSTheme.Font.body)
                    }
                    .padding(TSTheme.Spacing.md)
                    .background(TSTheme.surfacePrimary)
                    .cornerRadius(TSTheme.Radius.md)
                    .padding(.horizontal, TSTheme.Spacing.lg)
                    .padding(.top, TSTheme.Spacing.sm)

                    if isLoadingFavorites {
                        Spacer()
                        ProgressView().tint(TSTheme.accent)
                        Spacer()
                    } else if filteredTalents.isEmpty {
                        Spacer()
                        VStack(spacing: TSTheme.Spacing.md) {
                            Image(systemName: "person.crop.circle.badge.questionmark")
                                .font(.system(size: 40)).foregroundColor(TSTheme.textTertiary)
                            Text("No saved talent to invite")
                                .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        }
                        Spacer()
                    } else {
                        List {
                            Section("Select Talent") {
                                ForEach(filteredTalents) { talent in
                                    Button {
                                        selectedTalentID = talent.id
                                    } label: {
                                        HStack(spacing: TSTheme.Spacing.md) {
                                            if let url = talent.profilePhotoURL, !url.isEmpty {
                                                TSAsyncImage(url: url, size: 40)
                                            } else {
                                                Circle()
                                                    .fill(TSTheme.accent.opacity(0.15))
                                                    .frame(width: 40, height: 40)
                                                    .overlay(Text(talent.avatarInitials).font(.system(size: 14, weight: .bold)).foregroundColor(TSTheme.accent))
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(talent.fullName)
                                                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                                if !talent.headline.isEmpty {
                                                    Text(talent.headline)
                                                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            Spacer()
                                            if selectedTalentID == talent.id {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundColor(TSTheme.accent)
                                            }
                                        }
                                    }
                                }
                            }
                            .listRowBackground(TSTheme.surfacePrimary)

                            if selectedTalentID != nil {
                                Section("Message (Optional)") {
                                    TextEditor(text: $message)
                                        .frame(minHeight: 60)
                                        .foregroundColor(TSTheme.textPrimary)
                                }
                                .listRowBackground(TSTheme.surfacePrimary)
                            }
                        }
                        .listStyle(.insetGrouped)
                        .scrollContentBackground(.hidden)
                    }

                    // Send button
                    if selectedTalentID != nil {
                        Button {
                            sendInvite()
                        } label: {
                            HStack {
                                if isSending {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                    Text("Send Invite")
                                }
                            }.frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                        .disabled(isSending)
                        .padding(TSTheme.Spacing.lg)
                    }
                }
            }
            .navigationTitle("Invite Talent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task { await loadFavorites() }
        }
    }

    private var filteredTalents: [TalentProfile] {
        if searchText.isEmpty { return favoriteTalents }
        return favoriteTalents.filter {
            $0.fullName.localizedCaseInsensitiveContains(searchText) ||
            $0.headline.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func sendInvite() {
        guard let talentID = selectedTalentID,
              let talent = favoriteTalents.first(where: { $0.id == talentID }),
              let uid = FirebaseService.shared.currentUserID else { return }
        isSending = true

        let producerName = ProducerStore.shared.producerProfile.fullName
        let invite = CastingInvite(
            castingCallID: call.id,
            castingCallTitle: call.title,
            producerID: uid,
            producerName: producerName.isEmpty ? "Producer" : producerName,
            talentID: talentID,
            talentName: talent.fullName,
            message: message.trimmingCharacters(in: .whitespaces)
        )

        Task {
            await inviteService.sendInvite(invite)
            isSending = false
            dismiss()
        }
    }

    private func loadFavorites() async {
        guard let uid = FirebaseService.shared.currentUserID else {
            isLoadingFavorites = false
            return
        }
        let db = Firestore.firestore()
        do {
            let favSnap = try await db.collection("users").document(uid)
                .collection("favorites").getDocuments()
            let ids = favSnap.documents.map(\.documentID)
            guard !ids.isEmpty else { isLoadingFavorites = false; return }

            var profiles: [TalentProfile] = []
            for batch in stride(from: 0, to: ids.count, by: 30) {
                let batchIDs = Array(ids[batch..<min(batch + 30, ids.count)])
                let snap = try await db.collection("talent_profiles")
                    .whereField(FieldPath.documentID(), in: batchIDs)
                    .getDocuments()
                for doc in snap.documents {
                    var data = doc.data()
                    data = FirebaseService.convertTimestamps(data)
                    guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
                          var talent = try? JSONDecoder().decode(TalentProfile.self, from: jsonData) else { continue }
                    talent.id = doc.documentID
                    profiles.append(talent)
                }
            }
            favoriteTalents = profiles
        } catch {
            print("⚠️ [InviteSheet] Load favorites failed: \(error.localizedDescription)")
        }
        isLoadingFavorites = false
    }
}

// MARK: - Talent Invites List (Talent side inbox)
struct TalentInvitesListView: View {
    let talentUID: String
    @StateObject private var inviteService = CastingInviteService.shared

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()

            if inviteService.talentInvites.isEmpty {
                VStack(spacing: TSTheme.Spacing.md) {
                    Image(systemName: "envelope.open")
                        .font(.system(size: 48)).foregroundColor(TSTheme.textTertiary)
                    Text("No Casting Invites")
                        .font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                    Text("When producers invite you to castings, they'll appear here.")
                        .font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                        .multilineTextAlignment(.center).padding(.horizontal, 40)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: TSTheme.Spacing.md) {
                        ForEach(inviteService.talentInvites) { invite in
                            InviteCard(invite: invite)
                        }
                    }.padding(TSTheme.Spacing.lg)
                }
            }
        }
        .navigationTitle("Casting Invites")
        .navigationBarTitleDisplayMode(.large)
        .task {
            inviteService.startTalentListener(talentUID: talentUID)
        }
    }
}

// MARK: - Invite Card
private struct InviteCard: View {
    let invite: CastingInvite
    @StateObject private var inviteService = CastingInviteService.shared
    @State private var isResponding = false

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(invite.castingCallTitle)
                        .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                    Text("From \(invite.producerName)")
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: invite.status.icon)
                    Text(invite.status.rawValue).font(TSTheme.Font.micro)
                }
                .foregroundColor(invite.status.color)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(invite.status.color.opacity(0.12))
                .cornerRadius(TSTheme.Radius.full)
            }

            // Message
            if !invite.message.isEmpty {
                Text(invite.message)
                    .font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                    .padding(TSTheme.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(TSTheme.surfacePrimary.opacity(0.5))
                    .cornerRadius(TSTheme.Radius.md)
            }

            // Date
            Text(invite.sentAt.formatted(date: .abbreviated, time: .shortened))
                .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)

            // Action buttons (only for pending)
            if invite.status == .pending {
                HStack(spacing: TSTheme.Spacing.md) {
                    Button {
                        isResponding = true
                        Task {
                            await inviteService.respondToInvite(inviteID: invite.id, callID: invite.castingCallID, accept: true)
                            isResponding = false
                        }
                    } label: {
                        HStack {
                            Image(systemName: "checkmark")
                            Text("Accept")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(TSTheme.success)
                        .foregroundColor(.white)
                        .cornerRadius(TSTheme.Radius.md)
                    }
                    .disabled(isResponding)

                    Button {
                        isResponding = true
                        Task {
                            await inviteService.respondToInvite(inviteID: invite.id, callID: invite.castingCallID, accept: false)
                            isResponding = false
                        }
                    } label: {
                        HStack {
                            Image(systemName: "xmark")
                            Text("Decline")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(TSTheme.danger.opacity(0.15))
                        .foregroundColor(TSTheme.danger)
                        .cornerRadius(TSTheme.Radius.md)
                    }
                    .disabled(isResponding)
                }
            }
        }
        .padding(TSTheme.Spacing.lg)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg).stroke(TSTheme.border, lineWidth: 0.5))
    }
}
