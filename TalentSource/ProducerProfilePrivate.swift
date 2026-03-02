// ProducerProfilePrivate.swift
// TalentSource — Private profile data for producers (owner-only read)
// Firestore path: producer_profiles_private/{uid}

import Foundation

// MARK: - Producer Plan
enum ProducerPlan: String, Codable, CaseIterable, Identifiable {
    case free   = "Free"
    case pro    = "Pro"
    case studio = "Studio"

    var id: String { rawValue }
}

// MARK: - Team Member
struct TeamMember: Identifiable, Codable {
    var id: String = UUID().uuidString
    var name: String = ""
    var email: String = ""
    var role: String = ""           // "Casting Associate", "Assistant", etc.
    var addedAt: Date = Date()
}

// MARK: - Producer Profile Private
struct ProducerProfilePrivate: Codable {
    var allowDMFrom: AllowDMFrom = .anyone
    var blockedUserIDs: [String] = []
    var plan: ProducerPlan = .free
    var teamMembers: [TeamMember] = []
    var showContactTo: ShowContactTo = .anyone
}
