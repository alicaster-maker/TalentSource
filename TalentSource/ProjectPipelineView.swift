// ProjectPipelineView.swift
// TalentSource — Project workspace with pipeline stages

import SwiftUI
import FirebaseFirestore

// MARK: - Projects List / Create
struct ProjectPipelineView: View {
    @EnvironmentObject var projectService: ProjectService
    @EnvironmentObject var payment: PaymentService
    @EnvironmentObject var authVM: AuthViewModel
    @State private var showCreate = false
    @State private var newTitle = ""
    @State private var newShowTitle = ""
    @State private var newGenre: RealityShowGenre = .adventure
    @State private var newDescription = ""

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()

            if projectService.projects.filter({ !$0.isArchived }).isEmpty && !showCreate {
                VStack(spacing: TSTheme.Spacing.lg) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 56)).foregroundColor(TSTheme.textTertiary)
                    Text("Create Your First Project")
                        .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                    Text("Organize talent into project workspaces with pipeline stages.")
                        .font(TSTheme.Font.body).foregroundColor(TSTheme.textSecondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 32)
                    Button { showCreate = true } label: {
                        HStack { Image(systemName: "plus"); Text("New Project") }
                    }.buttonStyle(GlowButtonStyle())
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: TSTheme.Spacing.md) {
                        ForEach(projectService.projects.filter { !$0.isArchived }) { project in
                            NavigationLink {
                                ProjectDetailView(project: project)
                                    .environmentObject(projectService)
                                    .environmentObject(payment)
                                    .environmentObject(authVM)
                            } label: {
                                projectRow(project)
                            }
                        }
                    }.padding(TSTheme.Spacing.lg)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showCreate = true } label: {
                            Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent)
                        }
                    }
                }
            }
        }
        .navigationTitle("Projects")
        .sheet(isPresented: $showCreate) { createSheet }
    }

    @ViewBuilder
    private func projectRow(_ project: ProjectWorkspace) -> some View {
        HStack(spacing: TSTheme.Spacing.md) {
            Image(systemName: project.genre.icon)
                .font(.system(size: 24))
                .foregroundColor(project.genre.color)
                .frame(width: 44, height: 44)
                .background(project.genre.color.opacity(0.12))
                .cornerRadius(TSTheme.Radius.md)

            VStack(alignment: .leading, spacing: 3) {
                Text(project.title)
                    .font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                if !project.showTitle.isEmpty {
                    Text(project.showTitle)
                        .font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12)).foregroundColor(TSTheme.textTertiary)
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private var createSheet: some View {
        NavigationStack {
            Form {
                Section("Project Details") {
                    TextField("Project Title *", text: $newTitle)
                    TextField("Show Title", text: $newShowTitle)
                    Picker("Genre", selection: $newGenre) {
                        ForEach(RealityShowGenre.allCases) { g in
                            Text(g.localizedName).tag(g)
                        }
                    }
                    TextField("Description", text: $newDescription, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TSTheme.background)
            .navigationTitle("New Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { showCreate = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create") {
                        let project = ProjectWorkspace(
                            title: newTitle.trimmingCharacters(in: .whitespaces),
                            showTitle: newShowTitle.trimmingCharacters(in: .whitespaces),
                            genre: newGenre,
                            description: newDescription.trimmingCharacters(in: .whitespaces)
                        )
                        Task { await projectService.createProject(project) }
                        newTitle = ""; newShowTitle = ""; newDescription = ""
                        showCreate = false
                    }
                    .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Project Detail (Pipeline Columns)
struct ProjectDetailView: View {
    let project: ProjectWorkspace
    @EnvironmentObject var projectService: ProjectService
    @EnvironmentObject var payment: PaymentService
    @EnvironmentObject var authVM: AuthViewModel
    @State private var selectedMember: ProjectMember? = nil
    @State private var showEditNotes = false

    var body: some View {
        ZStack {
            TSTheme.background.ignoresSafeArea()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: TSTheme.Spacing.md) {
                    ForEach(PipelineStage.allCases) { stage in
                        pipelineColumn(stage: stage)
                    }
                }
                .padding(TSTheme.Spacing.lg)
            }
        }
        .navigationTitle(project.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            projectService.startMembersListener(projectID: project.id)
        }
        .sheet(item: $selectedMember) { member in
            MemberDetailSheet(member: member, projectID: project.id)
                .environmentObject(projectService)
        }
    }

    @ViewBuilder
    private func pipelineColumn(stage: PipelineStage) -> some View {
        let members = projectService.currentMembers.filter { $0.stage == stage }
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            // Column header
            HStack(spacing: 6) {
                Image(systemName: stage.icon)
                    .font(.system(size: 12)).foregroundColor(stage.color)
                Text(stage.rawValue)
                    .font(TSTheme.Font.caption).fontWeight(.semibold).foregroundColor(stage.color)
                Spacer()
                Text("\(members.count)")
                    .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
            }
            .padding(.horizontal, TSTheme.Spacing.sm)

            // Member cards
            ForEach(members) { member in
                Button { selectedMember = member } label: {
                    ProjectMemberRow(member: member)
                }
            }

            if members.isEmpty {
                Text("No talent")
                    .font(TSTheme.Font.micro)
                    .foregroundColor(TSTheme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, TSTheme.Spacing.lg)
            }
        }
        .frame(width: 180)
        .padding(TSTheme.Spacing.sm)
        .background(TSTheme.surfacePrimary.opacity(0.5))
        .cornerRadius(TSTheme.Radius.lg)
    }
}

// MARK: - Project Member Row
struct ProjectMemberRow: View {
    let member: ProjectMember

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let url = member.talentPhotoURL, !url.isEmpty {
                    TSAsyncImage(url: url, size: 32)
                } else {
                    Circle()
                        .fill(TSTheme.accent.opacity(0.15))
                        .frame(width: 32, height: 32)
                        .overlay(
                            Text(String(member.talentName.prefix(1)).uppercased())
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(TSTheme.accent)
                        )
                }
                Text(member.talentName)
                    .font(TSTheme.Font.caption).foregroundColor(TSTheme.textPrimary)
                    .lineLimit(1)
            }

            // Tags
            if !member.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(member.tags.prefix(2), id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(TSTheme.accent)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(TSTheme.accent.opacity(0.1))
                            .cornerRadius(4)
                    }
                }
            }

            if !member.notes.isEmpty {
                Text(member.notes)
                    .font(.system(size: 10))
                    .foregroundColor(TSTheme.textTertiary)
                    .lineLimit(1)
            }
        }
        .padding(TSTheme.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md).stroke(TSTheme.border, lineWidth: 0.5))
    }
}

// MARK: - Member Detail Sheet (change stage, edit notes/tags)
struct MemberDetailSheet: View {
    let member: ProjectMember
    let projectID: String
    @EnvironmentObject var projectService: ProjectService
    @Environment(\.dismiss) private var dismiss
    @State private var notes: String
    @State private var tags: [String]
    @State private var newTag = ""

    init(member: ProjectMember, projectID: String) {
        self.member = member
        self.projectID = projectID
        _notes = State(initialValue: member.notes)
        _tags = State(initialValue: member.tags)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Pipeline Stage") {
                    ForEach(PipelineStage.allCases) { stage in
                        Button {
                            Task {
                                await projectService.updateMemberStage(member.id, projectID: projectID, stage: stage)
                                dismiss()
                            }
                        } label: {
                            HStack {
                                Image(systemName: stage.icon).foregroundColor(stage.color)
                                Text(stage.rawValue).foregroundColor(TSTheme.textPrimary)
                                Spacer()
                                if member.stage == stage {
                                    Image(systemName: "checkmark").foregroundColor(TSTheme.accent)
                                }
                            }
                        }
                    }
                }

                Section("Tags") {
                    HStack {
                        TextField("Add tag", text: $newTag)
                        Button {
                            let t = newTag.trimmingCharacters(in: .whitespaces)
                            guard !t.isEmpty, !tags.contains(t) else { return }
                            tags.append(t)
                            newTag = ""
                        } label: {
                            Image(systemName: "plus.circle.fill").foregroundColor(TSTheme.accent)
                        }
                    }
                    ForEach(tags, id: \.self) { tag in
                        HStack {
                            Text(tag)
                            Spacer()
                            Button { tags.removeAll { $0 == tag } } label: {
                                Image(systemName: "xmark.circle").foregroundColor(TSTheme.danger)
                            }
                        }
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TSTheme.background)
            .navigationTitle(member.talentName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        Task {
                            await projectService.updateMemberNotes(member.id, projectID: projectID, notes: notes, tags: tags)
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}
