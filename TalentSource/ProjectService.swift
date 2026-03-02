// ProjectService.swift
// TalentSource — Producer Project Workspace & Pipeline Management

import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class ProjectService: ObservableObject {
    static let shared = ProjectService()

    @Published var projects: [ProjectWorkspace] = []
    @Published var currentMembers: [ProjectMember] = []

    private var projectsListener: ListenerRegistration?
    private var membersListener: ListenerRegistration?

    private init() {
        NotificationCenter.default.addObserver(
            forName: .tsSignOut, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.stopListeners() }
        }
    }

    // MARK: - Listeners

    func startListener(producerUID: String) {
        projectsListener?.remove()
        let db = Firestore.firestore()
        projectsListener = db.collection("producers").document(producerUID)
            .collection("projects")
            .order(by: "createdAt", descending: true)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else { return }
                Task { @MainActor in
                    self.projects = docs.compactMap { Self.decodeProject($0) }
                }
            }
    }

    func startMembersListener(projectID: String) {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        membersListener?.remove()
        let db = Firestore.firestore()
        membersListener = db.collection("producers").document(uid)
            .collection("projects").document(projectID)
            .collection("members")
            .order(by: "addedAt", descending: false)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self, let docs = snapshot?.documents else { return }
                Task { @MainActor in
                    self.currentMembers = docs.compactMap { Self.decodeMember($0) }
                }
            }
    }

    func stopListeners() {
        projectsListener?.remove()
        projectsListener = nil
        membersListener?.remove()
        membersListener = nil
        projects = []
        currentMembers = []
    }

    // MARK: - CRUD

    func createProject(_ project: ProjectWorkspace) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        var p = project
        p.producerUID = uid
        let db = Firestore.firestore()
        guard let data = Self.encode(p) else { return }
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(p.id).setData(data)
            print("✅ [ProjectService] Created project: \(p.title)")
        } catch {
            print("⚠️ [ProjectService] Create failed: \(error.localizedDescription)")
        }
    }

    func updateProject(_ project: ProjectWorkspace) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        var p = project
        p.updatedAt = Date()
        let db = Firestore.firestore()
        guard let data = Self.encode(p) else { return }
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(p.id).setData(data, merge: true)
        } catch {
            print("⚠️ [ProjectService] Update failed: \(error.localizedDescription)")
        }
    }

    func archiveProject(_ projectID: String) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(projectID)
                .updateData(["isArchived": true, "updatedAt": Timestamp(date: Date())])
        } catch {
            print("⚠️ [ProjectService] Archive failed: \(error.localizedDescription)")
        }
    }

    func deleteProject(_ projectID: String) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(projectID).delete()
        } catch {
            print("⚠️ [ProjectService] Delete failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Members

    func addMember(_ member: ProjectMember, to projectID: String) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        guard let data = Self.encodeMember(member) else { return }
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(projectID)
                .collection("members").document(member.id).setData(data)

            logActivity(projectID: projectID, action: "added", talentName: member.talentName)
            print("✅ [ProjectService] Added member: \(member.talentName)")
        } catch {
            print("⚠️ [ProjectService] Add member failed: \(error.localizedDescription)")
        }
    }

    func updateMemberStage(_ talentUID: String, projectID: String, stage: PipelineStage) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(projectID)
                .collection("members").document(talentUID)
                .updateData([
                    "stage": stage.rawValue,
                    "updatedAt": Timestamp(date: Date())
                ])

            let name = currentMembers.first(where: { $0.id == talentUID })?.talentName ?? ""
            logActivity(projectID: projectID, action: "moved to \(stage.rawValue)", talentName: name)
        } catch {
            print("⚠️ [ProjectService] Update stage failed: \(error.localizedDescription)")
        }
    }

    func updateMemberNotes(_ talentUID: String, projectID: String, notes: String, tags: [String]) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            try await db.collection("producers").document(uid)
                .collection("projects").document(projectID)
                .collection("members").document(talentUID)
                .updateData([
                    "notes": notes,
                    "tags": tags,
                    "updatedAt": Timestamp(date: Date())
                ])
        } catch {
            print("⚠️ [ProjectService] Update notes failed: \(error.localizedDescription)")
        }
    }

    func removeMember(_ talentUID: String, from projectID: String) async {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        do {
            let name = currentMembers.first(where: { $0.id == talentUID })?.talentName ?? ""
            try await db.collection("producers").document(uid)
                .collection("projects").document(projectID)
                .collection("members").document(talentUID).delete()
            logActivity(projectID: projectID, action: "removed", talentName: name)
        } catch {
            print("⚠️ [ProjectService] Remove member failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Activity Log

    func logActivity(projectID: String, action: String, talentName: String) {
        guard let uid = FirebaseService.shared.currentUserID else { return }
        let db = Firestore.firestore()
        let data: [String: Any] = [
            "action": action,
            "talentName": talentName,
            "timestamp": FieldValue.serverTimestamp()
        ]
        Task {
            try? await db.collection("producers").document(uid)
                .collection("projects").document(projectID)
                .collection("activity").addDocument(data: data)
        }
    }

    // MARK: - Encoding / Decoding

    private static func encode(_ project: ProjectWorkspace) -> [String: Any]? {
        guard let jsonData = try? JSONEncoder().encode(project),
              var dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return nil }
        for key in ["createdAt", "updatedAt"] {
            if let epoch = dict[key] as? TimeInterval {
                dict[key] = Timestamp(date: Date(timeIntervalSince1970: epoch))
            }
        }
        return dict
    }

    private static func encodeMember(_ member: ProjectMember) -> [String: Any]? {
        guard let jsonData = try? JSONEncoder().encode(member),
              var dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return nil }
        for key in ["addedAt", "updatedAt"] {
            if let epoch = dict[key] as? TimeInterval {
                dict[key] = Timestamp(date: Date(timeIntervalSince1970: epoch))
            }
        }
        return dict
    }

    private static func decodeProject(_ doc: DocumentSnapshot) -> ProjectWorkspace? {
        guard var data = doc.data() else { return nil }
        data = FirebaseService.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
              var project = try? JSONDecoder().decode(ProjectWorkspace.self, from: jsonData) else { return nil }
        project.id = doc.documentID
        return project
    }

    private static func decodeMember(_ doc: DocumentSnapshot) -> ProjectMember? {
        guard var data = doc.data() else { return nil }
        data = FirebaseService.convertTimestamps(data)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
              var member = try? JSONDecoder().decode(ProjectMember.self, from: jsonData) else { return nil }
        member.id = doc.documentID
        return member
    }
}
