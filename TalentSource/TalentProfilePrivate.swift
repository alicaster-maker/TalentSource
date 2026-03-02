// TalentProfilePrivate.swift
// TalentSource — Private profile data (owner-only read)
// Firestore path: talent_profiles_private/{uid}

import Foundation

struct TalentProfilePrivate: Codable {
    var contactPreference: ContactPreference = .followersOnly
    var legalName: String = ""
    var passportHeld: Bool = false
    var workPermitHeld: Bool = false
    var blockedUserIDs: [String] = []
    var showAgeExact: Bool = false
    var allowDMFrom: AllowDMFrom = .followersOnly
    var showContactTo: ShowContactTo = .nobody
}
