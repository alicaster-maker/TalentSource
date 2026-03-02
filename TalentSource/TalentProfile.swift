// TalentProfile.swift
// TalentSource
// The Talent Matrix — Hyper-Detailed Data Model

import Foundation
import SwiftUI

// MARK: - Talent Profile (Main Entity)
struct TalentProfile: Identifiable, Codable {
    var id: String = UUID().uuidString
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    
    // ── Core Identity ──────────────────────────────────
    var firstName: String = ""
    var lastName: String = ""
    var stageName: String?
    var handle: String = ""                // unique @username
    var email: String = ""
    var phone: String = ""
    var gender: Gender = .preferNotToSay
    var dateOfBirth: Date = Date()
    var ethnicity: Ethnicity = .other
    var nationality: String = ""
    var cityOfResidence: String = ""
    var stateOrCountry: String = ""
    var pronouns: String?
    var coverPhotoURL: String?             // banner/hero image
    var lastActiveAt: Date = Date()
    var experienceLevel: ExperienceLevel = .beginner
    
    // ── Reality Show Preferences ───────────────────────
    var preferredGenres: [RealityShowGenre] = []     // which reality show types they want
    var preferredProjectTypes: [ProjectType] = []    // for work history project type
    var archetypes: [Archetype] = []                 // on-screen persona
    var willingToTravel: Bool = true
    var willingToRelocate: Bool = false
    var fitnessLevel: FitnessLevel = .average
    var hasPreviousRealityExperience: Bool = false
    var previousShows: [String] = []                 // shows they've appeared on
    var personalityTags: [String] = []               // "Competitive", "Funny", "Adventurous" etc.
    var unionStatus: UnionStatus = .nonUnion
    var availability: AvailabilityStatus = .available
    var availabilityInfo: AvailabilityInfo = AvailabilityInfo()
    var agencyName: String?
    var agentContact: String?
    var managerName: String?
    var managerContact: String?
    
    // ── Profile Analytics ──────────────────────────────
    var profileViews: Int = 0
    var profileViews30d: Int = 0
    var profileViewers: [ProfileViewEntry] = []
    var isProfileVisible: Bool = true
    var hasUnlockedViewers: Bool = false   // paid $5 to see who viewed
    var favoriteCount: Int = 0             // how many producers favorited this talent
    var savesCount: Int = 0                // how many times profile was saved
    var followersCount: Int = 0            // denormalized follower count
    var followingCount: Int = 0            // denormalized following count
    var searchIndex: [String] = []         // precomputed search tokens
    
    // ── Physical Attributes ────────────────────────────
    var heightCm: Int = 170
    var weightKg: Double = 70.0
    var eyeColor: EyeColor = .brown
    var hairColor: HairColor = .brown
    var hairLength: String = ""
    var skinTone: String = ""
    var bodyType: BodyType = .average
    var shoeSize: String = ""
    var waistSize: String = ""
    var chestSize: String = ""
    var tattoos: String?
    var piercings: String?
    var distinguishingFeatures: String?
    
    // ── Visa & Travel ──────────────────────────────────
    var countryCode: String = ""           // ISO country code e.g. "US"
    var passportCountries: [String] = []
    var driversLicense: Bool = true
    var ownsCar: Bool = false
    var usVisa: VisaEntry?
    var europeanVisa: VisaEntry?
    
    // ── Languages ──────────────────────────────────────
    var languages: [LanguageSkill] = []
    
    // ── Skills & Training ──────────────────────────────
    var skills: [TalentSkill] = []
    var education: [EducationEntry] = []
    
    // ── Work History ───────────────────────────────────
    var workHistory: [WorkHistoryEntry] = []
    
    // ── Medical Notes ──────────────────────────────────
    var medicalNotes: MedicalNotes = MedicalNotes()
    
    // ── Social Stats ───────────────────────────────────
    var socialStats: SocialStats = SocialStats()
    
    // ── Media Assets ───────────────────────────────────
    var profilePhotoURL: String?
    var headshotURLs: [String] = []
    var selfTapeVideoURL: String?          // max 60s self tape (new system)
    var selfTapeUploadedAt: Date?          // when it was last updated
    var selfTapeViewerIDs: [String] = []   // IDs of producers who viewed
    var selfTapeViewCount: Int = 0         // total view count
    var whyMeVideoURL: String?
    var reelURL: String?
    var resumeURL: String?
    var mediaItems: [MediaItem] = []       // structured media portfolio

    // ── DM Permissions (denormalized for public read) ──
    var allowDMFrom: AllowDMFrom = .followersOnly
    
    // ── Bio & Pitch ────────────────────────────────────
    var bio: String = ""
    var headline: String = ""
    var whyMeText: String = ""
    
    // ── Payment & Rates ────────────────────────────────
    var dayRate: Double?
    var weeklyRate: Double?
    var isVerified: Bool = false
    var verificationBadges: [VerificationBadge] = []
    var isPremium: Bool = false
    
    // MARK: - Computed Properties
    var fullName: String {
        let display = stageName ?? "\(firstName) \(lastName)"
        return display.trimmingCharacters(in: .whitespaces)
    }

    var avatarInitials: String {
        let parts = fullName.split(separator: " ")
        return parts.prefix(2).compactMap { $0.first }.map(String.init).joined()
    }
    
    // Stored fame tier (set manually or auto-calculated)
    var fameTier: FameTier = .undiscovered

    var computedFameTier: FameTier {
        let followers = socialStats.totalFollowers
        let workCount = workHistory.count
        let featuredCount = workHistory.filter { $0.isFeatured }.count
        var score = 0
        if followers >= 10_000_000 { score += 5 }
        else if followers >= 2_000_000 { score += 4 }
        else if followers >= 500_000  { score += 3 }
        else if followers >= 50_000   { score += 2 }
        else if followers >= 1_000    { score += 1 }
        score += min(featuredCount, 3)
        score += min(workCount / 3, 2)
        switch score {
        case 7...: return .icon
        case 6:    return .megastar
        case 5:    return .star
        case 3...4: return .established
        case 1...2: return .rising
        default:   return .undiscovered
        }
    }
    
    var age: Int {
        Calendar.current.dateComponents([.year], from: dateOfBirth, to: Date()).year ?? 0
    }
    
    var heightFormatted: String {
        let totalInches = Int(round(Double(heightCm) / 2.54))
        let feet = totalInches / 12
        let inches = totalInches % 12
        return "\(feet)'\(inches)\" (\(heightCm)cm)"
    }
    
    var primaryArchetype: Archetype? {
        archetypes.first
    }
    
    var topLanguages: [LanguageSkill] {
        Array(languages.sorted { $0.proficiency.rank > $1.proficiency.rank }.prefix(3))
    }
    
    var recentWork: [WorkHistoryEntry] {
        Array(workHistory.sorted { $0.year > $1.year }.prefix(5))
    }
    
    var profileCompletionPercentage: Double {
        var filled = 0
        let total = 15
        
        if !firstName.isEmpty { filled += 1 }
        if !lastName.isEmpty { filled += 1 }
        if profilePhotoURL != nil { filled += 1 }
        if !archetypes.isEmpty { filled += 1 }
        if !languages.isEmpty { filled += 1 }
        if !skills.isEmpty { filled += 1 }
        if !workHistory.isEmpty { filled += 1 }
        if selfTapeVideoURL != nil { filled += 1 }
        if !bio.isEmpty { filled += 1 }
        if dayRate != nil { filled += 1 }
        if heightCm > 0 { filled += 1 }
        if !countryCode.isEmpty { filled += 1 }
        if !headline.isEmpty { filled += 1 }
        if resumeURL != nil { filled += 1 }
        if whyMeVideoURL != nil { filled += 1 }
        
        return Double(filled) / Double(total)
    }
}

// MARK: - Availability Info
struct AvailabilityInfo: Codable {
    var status: AvailabilityStatus = .available
    var notes: String = ""
    var travelReady: Bool = true
    var passportReady: Bool = false
}

// MARK: - Structured Media Item
struct MediaItem: Identifiable, Codable {
    var id: String = UUID().uuidString
    var type: MediaItemType = .photo
    var url: String = ""
    var thumbnailURL: String?
    var caption: String = ""
    var uploadedAt: Date = Date()
    var isPrimary: Bool = false
}

// MARK: - Verification Badge
struct VerificationBadge: Identifiable, Codable {
    var id: String = UUID().uuidString
    var type: String = "identity"      // identity, agency, background
    var issuedBy: String = ""
    var issuedAt: Date = Date()
    var expiresAt: Date?
}

// MARK: - Sub-Models

struct LanguageSkill: Identifiable, Codable {
    var id: String = UUID().uuidString
    var language: Language
    var proficiency: LanguageProficiency
}

extension LanguageProficiency {
    var rank: Int {
        switch self {
        case .native: return 4
        case .fluent: return 3
        case .conversational: return 2
        case .basic: return 1
        }
    }
}

struct TalentSkill: Identifiable, Codable {
    var id: String = UUID().uuidString
    var category: SkillCategory
    var name: String
    var yearsOfExperience: Int = 0
    var certifications: [String] = []
}

struct EducationEntry: Identifiable, Codable {
    var id: String = UUID().uuidString
    var institution: String
    var degree: String
    var fieldOfStudy: String
    var yearCompleted: Int
}

// MARK: - Reality Show Participation Types
enum ShowParticipationRole: String, Codable, CaseIterable, Identifiable {
    case contestant    = "Contestant"
    case winner        = "Winner"
    case runnerUp      = "Runner-Up"
    case finalThree    = "Final 3"
    case castMember    = "Cast Member"
    case recurringGuest = "Recurring Guest"
    case host          = "Host"
    case judge         = "Judge"
    case mentor        = "Mentor"
    case wildcard      = "Wildcard Entry"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .winner:        return "trophy.fill"
        case .runnerUp:      return "medal.fill"
        case .finalThree:    return "star.circle.fill"
        case .host:          return "mic.fill"
        case .judge:         return "person.badge.key.fill"
        case .mentor:        return "person.2.fill"
        default:             return "tv.fill"
        }
    }

    var localizedName: String {
        switch self {
        case .contestant:     return lz("role_contestant")
        case .winner:         return lz("role_winner")
        case .runnerUp:       return lz("role_runner_up")
        case .finalThree:     return lz("role_final_three")
        case .castMember:     return lz("role_cast_member")
        case .recurringGuest: return lz("role_recurring_guest")
        case .host:           return lz("role_host")
        case .judge:          return lz("role_judge")
        case .mentor:         return lz("role_mentor")
        case .wildcard:       return lz("role_wildcard")
        }
    }
}

enum TVNetwork: String, Codable, CaseIterable, Identifiable {
    case netflix    = "Netflix"
    case hbo        = "HBO / Max"
    case amazon     = "Amazon Prime"
    case hulu       = "Hulu"
    case disney     = "Disney+"
    case nbc        = "NBC"
    case abc        = "ABC"
    case cbs        = "CBS"
    case fox        = "FOX"
    case bravo      = "Bravo"
    case mtv        = "MTV"
    case e          = "E!"
    case vh1        = "VH1"
    case tlc        = "TLC"
    case aetv       = "A&E"
    case discovery  = "Discovery"
    case bbc        = "BBC"
    case itv        = "ITV"
    case channel4   = "Channel 4"
    case other      = "Other / Independent"

    var id: String { rawValue }

    var flag: String {
        switch self {
        case .bbc, .itv, .channel4: return "🇬🇧"
        default: return "📺"
        }
    }
}

struct WorkHistoryEntry: Identifiable, Codable {
    var id: String = UUID().uuidString
    var showName: String                              // Show title: "Survivor", "Love Island", etc.
    var genre: RealityShowGenre = .adventure          // Show genre
    var network: TVNetwork = .netflix                 // Which channel/platform
    var participationRole: ShowParticipationRole = .contestant  // How they participated
    var season: String = ""                           // "Season 3", "Series 12", etc.
    var year: Int = Calendar.current.component(.year, from: Date())
    var achievement: String = ""                      // "Made it to final 5", "Won immunity 3x", etc.
    var isFeatured: Bool = false
    var isPinned: Bool = false                        // pinned to top of credits
    var mediaURL: String?                             // clip/photo from the show

    // Legacy compatibility
    var projectTitle: String { showName }
}

struct MedicalNotes: Codable {
    var allergies: [String] = []
    var phobias: [String] = []
    var dietaryRestrictions: [String] = []
    var mobilityLimitations: String?
    var canSwim: Bool = true
    var comfortWithHeights: Bool = true
    var comfortWithAnimals: Bool = true
    var comfortWithFirearms: Bool = false
    var additionalNotes: String?
}

struct SocialStats: Codable {
    var instagramHandle: String?
    var instagramFollowers: Int = 0
    var tiktokHandle: String?
    var tiktokFollowers: Int = 0
    var youtubeHandle: String?
    var youtubeSubscribers: Int = 0
    var twitterHandle: String?
    var twitterFollowers: Int = 0
    var imdbProfileURL: String?
    var personalWebsite: String?
    
    var totalFollowers: Int {
        instagramFollowers + tiktokFollowers + youtubeSubscribers + twitterFollowers
    }
    
    var totalFollowersFormatted: String {
        let total = totalFollowers
        if total >= 1_000_000 {
            return String(format: "%.1fM", Double(total) / 1_000_000)
        } else if total >= 1_000 {
            return String(format: "%.1fK", Double(total) / 1_000)
        }
        return "\(total)"
    }
    
    var dominantPlatform: String {
        let platforms = [
            ("Instagram", instagramFollowers),
            ("TikTok", tiktokFollowers),
            ("YouTube", youtubeSubscribers),
            ("Twitter", twitterFollowers)
        ]
        return platforms.max(by: { $0.1 < $1.1 })?.0 ?? "None"
    }
}

// MARK: - Producer Profile
struct ProducerProfile: Identifiable, Codable {
    var id: String = UUID().uuidString
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var firstName: String = ""
    var lastName: String = ""
    var handle: String = ""                     // unique @username
    var age: Int = 0
    var email: String = ""
    var company: String = ""
    var title: String = ""          // e.g. "Executive Producer", "Casting Director"
    var phone: String = ""
    var location: String = ""       // City, Country
    var profilePhotoURL: String?
    var coverPhotoURL: String?                  // banner/hero image
    var companyLogoURL: String?
    var bio: String = ""
    var imdbLink: String = ""
    var website: String = ""
    var instagramHandle: String = ""
    var linkedInURL: String = ""
    var lastActiveAt: Date = Date()

    // Networks & Clients
    var networksOrClients: [String] = []

    // Verification
    var verificationBadges: [VerificationBadge] = []

    // Genre specialties — what reality show types they work on
    var genreSpecialties: [RealityShowGenre] = []

    // Projects
    var completedProjects: [ProducerProject] = []
    var activeProjects: [ProducerProject] = []

    // Stats (denormalized)
    var followersCount: Int = 0
    var followingCount: Int = 0
    var activeCastingsCount: Int = 0
    var hiresCount: Int = 0

    var isPremium: Bool = false

    var fullName: String {
        "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
    }

    var displayName: String {
        company.isEmpty ? fullName : company
    }
}

struct ProducerProject: Identifiable, Codable {
    var id: String = UUID().uuidString
    var title: String = ""
    var type: ProjectType = .film
    var role: String = ""       // their role: director, exec producer, etc.
    var year: Int = Calendar.current.component(.year, from: Date())
    var description: String = ""
    var isActive: Bool = false
}

// MARK: - Project Workspace (Producer's casting workspace bucket)
struct ProjectWorkspace: Identifiable, Codable {
    var id: String = UUID().uuidString
    var producerUID: String = ""
    var title: String = ""
    var showTitle: String = ""
    var genre: RealityShowGenre = .adventure
    var description: String = ""
    var castingCallIDs: [String] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isArchived: Bool = false
}

// MARK: - Project Member (talent in a pipeline)
struct ProjectMember: Identifiable, Codable {
    var id: String = ""                         // = talentUID
    var talentName: String = ""
    var talentPhotoURL: String?
    var stage: PipelineStage = .saved
    var tags: [String] = []
    var notes: String = ""
    var addedAt: Date = Date()
    var updatedAt: Date = Date()
    var source: String = ""                     // "discovery", "application", "invite"
}

// MARK: - Pipeline Stage
enum PipelineStage: String, Codable, CaseIterable, Identifiable {
    case saved       = "Saved"
    case contacted   = "Contacted"
    case audition    = "Audition"
    case shortlisted = "Shortlisted"
    case finalist    = "Finalist"
    case hired       = "Hired"
    case rejected    = "Rejected"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .saved:       return "bookmark.fill"
        case .contacted:   return "envelope.fill"
        case .audition:    return "video.fill"
        case .shortlisted: return "star.fill"
        case .finalist:    return "trophy.fill"
        case .hired:       return "checkmark.seal.fill"
        case .rejected:    return "xmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .saved:       return TSTheme.textTertiary
        case .contacted:   return TSTheme.info
        case .audition:    return TSTheme.accent
        case .shortlisted: return .orange
        case .finalist:    return .purple
        case .hired:       return TSTheme.success
        case .rejected:    return TSTheme.danger
        }
    }

    var sortOrder: Int {
        switch self {
        case .saved: return 0; case .contacted: return 1; case .audition: return 2
        case .shortlisted: return 3; case .finalist: return 4; case .hired: return 5
        case .rejected: return 6
        }
    }
}

// MARK: - Casting Invite
struct CastingInvite: Identifiable, Codable {
    var id: String = UUID().uuidString
    var castingCallID: String = ""
    var castingCallTitle: String = ""
    var producerID: String = ""
    var producerName: String = ""
    var talentID: String = ""
    var talentName: String = ""
    var message: String = ""
    var status: InviteStatus = .pending
    var sentAt: Date = Date()
    var respondedAt: Date?
}

// MARK: - Invite Status
enum InviteStatus: String, Codable, CaseIterable, Identifiable {
    case pending  = "Pending"
    case accepted = "Accepted"
    case declined = "Declined"
    case expired  = "Expired"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .pending:  return "clock"
        case .accepted: return "checkmark.circle.fill"
        case .declined: return "xmark.circle"
        case .expired:  return "clock.badge.exclamationmark"
        }
    }

    var color: Color {
        switch self {
        case .pending:  return TSTheme.textTertiary
        case .accepted: return TSTheme.success
        case .declined: return TSTheme.danger
        case .expired:  return TSTheme.warning
        }
    }
}

// MARK: - Casting Call
// Whether this is a single-role or open-call (multiple roles)
enum CastingCallType: String, Codable, CaseIterable, Identifiable {
    case singleRole  = "Single Role"
    case openCall    = "Open Call"
    var id: String { rawValue }
    var icon: String { self == .singleRole ? "person.fill" : "person.3.fill" }
    var description: String {
        switch self {
        case .singleRole: return "You're looking for one specific type of person"
        case .openCall:   return "You're casting multiple roles at once"
        }
    }
}

struct RoleListing: Identifiable, Codable {
    var id: String = UUID().uuidString
    var roleName: String = ""         // e.g. "Female Lead", "Comic Relief"
    var persona: Archetype = .theHero
    var genderPreference: String = "Any"
    var ageMin: Int = 18
    var ageMax: Int = 40
    var count: Int = 1                // how many people needed for this role
    var notes: String = ""
}

struct CastingCall: Identifiable, Codable {
    var id: String = UUID().uuidString
    var producerID: String = ""
    var producerName: String = ""
    var producerCompany: String = ""
    var createdAt: Date = Date()

    // Type: single role vs open call
    var castingType: CastingCallType = .singleRole

    // Content
    var title: String = ""
    var projectTitle: String = ""
    var showTitle: String = ""        // official show name if known
    var realityGenre: RealityShowGenre = .adventure
    var description: String = ""
    var characterDescription: String = ""

    // Language requirements
    var requiredLanguages: [String] = []
    var preferredLanguages: [String] = []

    // Single-role requirements (used when castingType == .singleRole)
    var ageMin: Int = 18
    var ageMax: Int = 65
    var genderPreference: String = "Any"
    var languages: [String] = []
    var desiredPersonas: [Archetype] = []
    var location: String = ""
    var deadline: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()

    // Open-call / bulk listings (used when castingType == .openCall)
    var roles: [RoleListing] = []
    var totalCastSize: Int = 1        // total people being cast
    var filmingDates: String = ""     // e.g. "March – May 2025"
    var filmingLocation: String = ""

    // Questionnaire
    var questions: [CastingQuestion] = []

    // Boost
    var isBoosted: Bool = false
    var boostExpiresAt: Date?
    var boostPlan: BoostPlan?

    var isExpired: Bool { deadline < Date() }
    var isBoostActive: Bool {
        guard isBoosted, let exp = boostExpiresAt else { return false }
        return exp > Date()
    }

    // Computed helpers
    var totalRolesCount: Int {
        castingType == .openCall ? roles.reduce(0) { $0 + $1.count } : 1
    }
    var maleCount: Int { roles.filter { $0.genderPreference == "Male" }.reduce(0) { $0 + $1.count } }
    var femaleCount: Int { roles.filter { $0.genderPreference == "Female" }.reduce(0) { $0 + $1.count } }
    var anyGenderCount: Int { roles.filter { $0.genderPreference == "Any" }.reduce(0) { $0 + $1.count } }
}

enum BoostPlan: String, Codable, CaseIterable, Identifiable {
    case tenDays   = "10 Days"
    case twentyDays = "20 Days"
    case thirtyDays = "30 Days"
    case threeMonths = "3 Months"

    var id: String { rawValue }
    var price: String {
        switch self {
        case .tenDays:    return "$10"
        case .twentyDays: return "$20"
        case .thirtyDays: return "$30"
        case .threeMonths: return "$100"
        }
    }
    var priceValue: Double {
        switch self { case .tenDays: return 10; case .twentyDays: return 20; case .thirtyDays: return 30; case .threeMonths: return 100 }
    }
    var days: Int {
        switch self { case .tenDays: return 10; case .twentyDays: return 20; case .thirtyDays: return 30; case .threeMonths: return 90 }
    }
    var icon: String { "bolt.fill" }
}


// MARK: - Mock Data
extension TalentProfile {
    static let mockTalents: [TalentProfile] = [

        // ── 1. Zeynep Kaya — Adventure / Dating, Wild Card ──
        {
            var p = TalentProfile()
            p.id = "talent_001"
            p.firstName = "Zeynep"
            p.lastName = "Kaya"
            p.headline = "Free-spirited adventurer with magnetic energy"
            p.gender = .female
            p.ethnicity = .middleEastern
            p.archetypes = [.theWildCard, .theDramaQueen]
            p.availability = .available
            p.heightCm = 168
            p.weightKg = 58
            p.eyeColor = .brown
            p.hairColor = .brown
            p.bodyType = .athletic
            p.fameTier = .rising
            p.preferredGenres = [.adventure, .dating, .travel]
            p.willingToTravel = true
            p.willingToRelocate = true
            p.fitnessLevel = .athletic
            p.hasPreviousRealityExperience = true
            p.previousShows = ["Survivor Turkey S3"]
            p.personalityTags = ["Competitive", "Spontaneous", "Charismatic", "Risk-Taker"]
            p.languages = [
                LanguageSkill(language: .turkish, proficiency: .native),
                LanguageSkill(language: .english, proficiency: .fluent)
            ]
            p.skills = [
                TalentSkill(category: .sports, name: "Rock Climbing", yearsOfExperience: 5),
                TalentSkill(category: .outdoor, name: "Wilderness Survival", yearsOfExperience: 3),
                TalentSkill(category: .physical, name: "Crossfit & HIIT", yearsOfExperience: 4),
                TalentSkill(category: .physical, name: "Martial Arts (Muay Thai)", yearsOfExperience: 3)
            ]
            p.workHistory = [
                WorkHistoryEntry(showName: "Survivor Turkey", genre: .adventure, network: .other, participationRole: .finalThree, season: "Season 2", year: 2023, achievement: "Reached the finale", isFeatured: true)
            ]
            p.socialStats = SocialStats(instagramHandle: "@zeynepkaya", instagramFollowers: 142_000, tiktokHandle: "@zeynep.kaya", tiktokFollowers: 380_000)
            p.bio = "Adventure junkie and natural storyteller. I thrive under pressure and know how to play the game while keeping it real. Looking for shows that push boundaries."
            p.isVerified = true
            p.countryCode = "TR"
            p.profileViews = 2140
            p.profilePhotoURL = "https://i.pravatar.cc/400?img=47"
            p.unionStatus = .nonUnion
            return p
        }(),

        // ── 2. Marcus Webb — Sports / Adventure, The Competitor ──
        {
            var p = TalentProfile()
            p.id = "talent_002"
            p.firstName = "Marcus"
            p.lastName = "Webb"
            p.headline = "Former pro athlete, unmatched drive"
            p.gender = .male
            p.ethnicity = .africanAmerican
            p.archetypes = [.theCompetitor, .theLeader]
            p.availability = .available
            p.heightCm = 192
            p.weightKg = 94
            p.eyeColor = .brown
            p.hairColor = .black
            p.bodyType = .muscular
            p.fameTier = .established
            p.preferredGenres = [.sports, .adventure, .gameShow]
            p.willingToTravel = true
            p.willingToRelocate = false
            p.fitnessLevel = .elite
            p.hasPreviousRealityExperience = false
            p.personalityTags = ["Leader", "Intense", "Disciplined", "Motivational"]
            p.languages = [
                LanguageSkill(language: .english, proficiency: .native)
            ]
            p.skills = [
                TalentSkill(category: .sports, name: "Basketball (Pro)", yearsOfExperience: 12),
                TalentSkill(category: .physical, name: "Personal Training", yearsOfExperience: 6),
                TalentSkill(category: .social, name: "Public Speaking", yearsOfExperience: 8)
            ]
            p.workHistory = [
                WorkHistoryEntry(showName: "NBA G League Docs", genre: .sports, network: .amazon, participationRole: .castMember, season: "2022", year: 2022, achievement: "Featured athlete", isFeatured: true)
            ]
            p.socialStats = SocialStats(instagramHandle: "@marcus_webb", instagramFollowers: 521_000, tiktokFollowers: 230_000, youtubeSubscribers: 95_000)
            p.bio = "10 years professional basketball. Retired at 32 to pursue media. I bring real athleticism and genuine competitiveness to every room I walk into."
            p.isVerified = true
            p.countryCode = "US"
            p.profileViews = 3870
            p.profilePhotoURL = "https://i.pravatar.cc/400?img=12"
            p.unionStatus = .nonUnion
            return p
        }(),

        // ── 3. Isabella Torres — Dating / Social Experiment, Love Interest ──
        {
            var p = TalentProfile()
            p.id = "talent_003"
            p.firstName = "Isabella"
            p.lastName = "Torres"
            p.headline = "Romantic at heart, drama follows me"
            p.gender = .female
            p.ethnicity = .latino
            p.archetypes = [.theLoveInterest, .theEmotional]
            p.availability = .available
            p.heightCm = 166
            p.weightKg = 55
            p.eyeColor = .brown
            p.hairColor = .brown
            p.bodyType = .curvy
            p.fameTier = .rising
            p.preferredGenres = [.dating, .socialExp, .family]
            p.willingToTravel = true
            p.willingToRelocate = true
            p.fitnessLevel = .fit
            p.hasPreviousRealityExperience = true
            p.previousShows = ["Love Island UK S9"]
            p.personalityTags = ["Emotional", "Authentic", "Romantic", "Loyal"]
            p.languages = [
                LanguageSkill(language: .english, proficiency: .native),
                LanguageSkill(language: .spanish, proficiency: .native)
            ]
            p.skills = [
                TalentSkill(category: .dancing, name: "Salsa & Bachata", yearsOfExperience: 10),
                TalentSkill(category: .performance, name: "Content Creation", yearsOfExperience: 4),
                TalentSkill(category: .social, name: "Hosting & Presenting", yearsOfExperience: 2)
            ]
            p.workHistory = [
                WorkHistoryEntry(showName: "Love Island UK", genre: .dating, network: .itv, participationRole: .finalThree, season: "Series 10", year: 2023, achievement: "Reached Top 5 couples", isFeatured: true)
            ]
            p.socialStats = SocialStats(instagramHandle: "@isabellatv", instagramFollowers: 890_000, tiktokHandle: "@isabella.torres", tiktokFollowers: 1_200_000)
            p.bio = "Love Island vet who wears her heart on her sleeve. I bring real emotion, real drama, and real love to the screen. Bilingual, passionate, and always authentic."
            p.isVerified = true
            p.countryCode = "GB"
            p.profileViews = 5640
            p.profilePhotoURL = "https://i.pravatar.cc/400?img=9"
            p.unionStatus = .nonUnion
            return p
        }(),

        // ── 4. Chef Ryo Tanaka — Cooking / Talent Competition, The Overconfident ──
        {
            var p = TalentProfile()
            p.id = "talent_004"
            p.firstName = "Ryo"
            p.lastName = "Tanaka"
            p.headline = "Michelin-trained chef, zero chill"
            p.gender = .male
            p.ethnicity = .asian
            p.archetypes = [.theOverdog, .theVillain]
            p.availability = .limited
            p.heightCm = 174
            p.weightKg = 70
            p.eyeColor = .brown
            p.hairColor = .black
            p.bodyType = .average
            p.fameTier = .established
            p.preferredGenres = [.cooking, .talentComp, .celebrity]
            p.willingToTravel = true
            p.willingToRelocate = false
            p.fitnessLevel = .average
            p.hasPreviousRealityExperience = true
            p.previousShows = ["Top Chef Season 21", "Iron Chef Japan"]
            p.personalityTags = ["Perfectionist", "Arrogant", "Brilliant", "Intense"]
            p.languages = [
                LanguageSkill(language: .japanese, proficiency: .native),
                LanguageSkill(language: .english, proficiency: .fluent),
                LanguageSkill(language: .french, proficiency: .conversational)
            ]
            p.skills = [
                TalentSkill(category: .culinary, name: "Japanese Fine Dining", yearsOfExperience: 15),
                TalentSkill(category: .culinary, name: "French Pastry", yearsOfExperience: 8),
                TalentSkill(category: .social, name: "TV Presenting", yearsOfExperience: 4)
            ]
            p.workHistory = [
                WorkHistoryEntry(showName: "Top Chef USA", genre: .cooking, network: .bravo, participationRole: .runnerUp, season: "Season 21", year: 2024, achievement: "Runner-up", isFeatured: true),
                WorkHistoryEntry(showName: "Iron Chef Japan", genre: .cooking, network: .other, participationRole: .winner, season: "2022 Special", year: 2022, achievement: "Defeated Iron Chef", isFeatured: true)
            ]
            p.socialStats = SocialStats(instagramHandle: "@chef.ryo", instagramFollowers: 340_000, youtubeSubscribers: 180_000)
            p.bio = "Two Michelin stars. Reality TV twice. I don't compete to make friends. If you want a villain who can actually cook, call me."
            p.isVerified = true
            p.countryCode = "JP"
            p.profileViews = 2980
            p.profilePhotoURL = "https://i.pravatar.cc/400?img=44"
            p.unionStatus = .nonUnion
            return p
        }(),

        // ── 5. Leila Ahmadi — Business / Social Experiment, The Strategist ──
        {
            var p = TalentProfile()
            p.id = "talent_005"
            p.firstName = "Leila"
            p.lastName = "Ahmadi"
            p.headline = "Serial entrepreneur, ruthless strategist"
            p.gender = .female
            p.ethnicity = .middleEastern
            p.archetypes = [.theStrategist, .theLeader]
            p.availability = .available
            p.heightCm = 172
            p.weightKg = 63
            p.eyeColor = .hazel
            p.hairColor = .black
            p.bodyType = .average
            p.fameTier = .rising
            p.preferredGenres = [.business, .socialExp, .gameShow]
            p.willingToTravel = true
            p.willingToRelocate = true
            p.fitnessLevel = .fit
            p.hasPreviousRealityExperience = false
            p.personalityTags = ["Strategic", "Ambitious", "Sharp", "Composed"]
            p.languages = [
                LanguageSkill(language: .arabic, proficiency: .native),
                LanguageSkill(language: .english, proficiency: .native),
                LanguageSkill(language: .french, proficiency: .fluent)
            ]
            p.skills = [
                TalentSkill(category: .business, name: "Startup & Venture", yearsOfExperience: 10),
                TalentSkill(category: .social, name: "Negotiation", yearsOfExperience: 10),
                TalentSkill(category: .social, name: "Public Speaking", yearsOfExperience: 7)
            ]
            p.workHistory = []
            p.socialStats = SocialStats(instagramHandle: "@leilaahmadi", instagramFollowers: 67_000, tiktokFollowers: 120_000)
            p.bio = "Founded 3 companies by 30. Never lost a negotiation. Reality TV is just business with cameras. Ready to show the world what a real strategist looks like."
            p.isVerified = true
            p.countryCode = "AE"
            p.profilePhotoURL = "https://i.pravatar.cc/400?img=25"
            p.profileViews = 1560
            p.unionStatus = .nonUnion
            return p
        }(),

        // ── 6. Jake O'Brien — Comedy / Game Show, The Comic Relief ──
        {
            var p = TalentProfile()
            p.id = "talent_006"
            p.firstName = "Jake"
            p.lastName = "O'Brien"
            p.headline = "Class clown, viral content king"
            p.gender = .male
            p.ethnicity = .caucasian
            p.archetypes = [.theComicRelief, .theFlirt]
            p.availability = .available
            p.heightCm = 180
            p.weightKg = 78
            p.eyeColor = .blue
            p.hairColor = .auburn
            p.bodyType = .average
            p.fameTier = .established
            p.preferredGenres = [.comedy, .gameShow, .dating]
            p.willingToTravel = true
            p.willingToRelocate = true
            p.fitnessLevel = .average
            p.hasPreviousRealityExperience = true
            p.previousShows = ["The Circle UK S4"]
            p.personalityTags = ["Funny", "Charming", "Quick-witted", "Social"]
            p.languages = [
                LanguageSkill(language: .english, proficiency: .native)
            ]
            p.skills = [
                TalentSkill(category: .performance, name: "Stand-up Comedy", yearsOfExperience: 6),
                TalentSkill(category: .performance, name: "Improv", yearsOfExperience: 5),
                TalentSkill(category: .social, name: "Hosting & MC", yearsOfExperience: 4)
            ]
            p.workHistory = [
                WorkHistoryEntry(showName: "The Circle UK", genre: .socialExp, network: .channel4, participationRole: .winner, season: "Series 5", year: 2023, achievement: "Series Winner", isFeatured: true)
            ]
            p.socialStats = SocialStats(instagramHandle: "@jakebrien", instagramFollowers: 1_800_000, tiktokHandle: "@jakebrien", tiktokFollowers: 4_200_000, youtubeSubscribers: 620_000)
            p.bio = "Won The Circle. 6M+ TikTok followers. People just like me on camera — probably because I'm genuinely funny and don't take myself seriously."
            p.isVerified = true
            p.countryCode = "GB"
            p.profileViews = 8920
            p.unionStatus = .nonUnion
            p.profilePhotoURL = "https://i.pravatar.cc/400?img=32"
            return p
        }()
    ]
}
