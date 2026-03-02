// Enums.swift
// TalentSource
// Reality Show Platform — Enum Definitions

import SwiftUI

// MARK: - User Type
enum UserType: String, Codable, CaseIterable {
    case talent   = "talent"
    case producer = "producer"

    var displayName: String {
        switch self {
        case .talent:   return "Talent"
        case .producer: return "Producer"
        }
    }

    var icon: String {
        switch self {
        case .talent:   return "star.fill"
        case .producer: return "video.fill"
        }
    }
}

// MARK: - Reality Show Genre
enum RealityShowGenre: String, Codable, CaseIterable, Identifiable {
    case adventure      = "Adventure & Survival"
    case dating         = "Dating & Love"
    case gameShow       = "Game Show"
    case talentComp     = "Talent Competition"
    case cooking        = "Cooking & Food"
    case travel         = "Travel & Lifestyle"
    case business       = "Business & Entrepreneurship"
    case socialExp      = "Social Experiment"
    case sports         = "Sports & Athletics"
    case fashion        = "Fashion & Beauty"
    case family         = "Family & Relationships"
    case makeover       = "Makeover & Transformation"
    case celebrity      = "Celebrity & Fame"
    case comedy         = "Comedy & Entertainment"
    case nature         = "Nature & Outdoors"
    case mystery        = "Mystery & Investigation"

    var id: String { rawValue }
    var localizedName: String {
        switch self {
        case .adventure:    return lz("genre_adventure")
        case .dating:       return lz("genre_dating")
        case .gameShow:     return lz("genre_gameshow")
        case .talentComp:   return lz("genre_talent")
        case .cooking:      return lz("genre_cooking")
        case .travel:       return lz("genre_travel")
        case .business:     return lz("genre_business")
        case .socialExp:    return lz("genre_social")
        case .sports:       return lz("genre_sports")
        case .fashion:      return lz("genre_fashion")
        case .family:       return lz("genre_family")
        case .makeover:     return lz("genre_makeover")
        case .celebrity:    return lz("genre_celebrity")
        case .comedy:       return lz("genre_comedy")
        case .nature:       return lz("genre_nature")
        case .mystery:      return lz("genre_mystery")
        }
    }

    var icon: String {
        switch self {
        case .adventure:  return "mountain.2.fill"
        case .dating:     return "heart.fill"
        case .gameShow:   return "trophy.fill"
        case .talentComp: return "star.fill"
        case .cooking:    return "fork.knife"
        case .travel:     return "airplane"
        case .business:   return "briefcase.fill"
        case .socialExp:  return "person.3.fill"
        case .sports:     return "sportscourt.fill"
        case .fashion:    return "tshirt.fill"
        case .family:     return "house.fill"
        case .makeover:   return "wand.and.stars"
        case .celebrity:  return "crown.fill"
        case .comedy:     return "face.smiling.fill"
        case .nature:     return "leaf.fill"
        case .mystery:    return "eye.fill"
        }
    }

    var color: Color {
        switch self {
        case .adventure:  return Color(hex: "E85D04")
        case .dating:     return .pink
        case .gameShow:   return .yellow
        case .talentComp: return .purple
        case .cooking:    return .orange
        case .travel:     return .cyan
        case .business:   return .blue
        case .socialExp:  return .indigo
        case .sports:     return .green
        case .fashion:    return .pink
        case .family:     return .mint
        case .makeover:   return .purple
        case .celebrity:  return Color(hex: "FFD700")
        case .comedy:     return .yellow
        case .nature:     return .green
        case .mystery:    return .gray
        }
    }

    var shortName: String {
        switch self {
        case .adventure:  return "Adventure"
        case .dating:     return "Dating"
        case .gameShow:   return "Game Show"
        case .talentComp: return "Talent"
        case .cooking:    return "Cooking"
        case .travel:     return "Travel"
        case .business:   return "Business"
        case .socialExp:  return "Social"
        case .sports:     return "Sports"
        case .fashion:    return "Fashion"
        case .family:     return "Family"
        case .makeover:   return "Makeover"
        case .celebrity:  return "Celebrity"
        case .comedy:     return "Comedy"
        case .nature:     return "Nature"
        case .mystery:    return "Mystery"
        }
    }
}

// MARK: - Reality Show Archetype (on-screen personality)
enum Archetype: String, Codable, CaseIterable, Identifiable {
    // Classic Reality TV personas
    case theVillain       = "The Villain"
    case theHero          = "The Hero"
    case theUndertdog     = "The Underdog"
    case theLoveInterest  = "The Love Interest"
    case theStrategist    = "The Strategist"
    case theWildCard      = "The Wild Card"
    case thePeacemaker    = "The Peacemaker"
    case theDramaQueen    = "The Drama Magnet"
    case theCompetitor    = "The Fierce Competitor"
    case theSweetheart    = "The Fan Favorite"
    case theComicRelief   = "The Comic Relief"
    case theLeader        = "The Natural Leader"
    case theFlirt         = "The Flirt"
    case theQuietOne      = "The Dark Horse"
    case theOverdog       = "The Overconfident"
    case theEmotional     = "The Emotional One"
    case thePhysical      = "The Athletic One"
    case theMystery       = "The Mysterious One"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .theVillain:      return "theatermask.and.paintbrush.fill"
        case .theHero:         return "shield.fill"
        case .theUndertdog:    return "arrow.up.right"
        case .theLoveInterest: return "heart.fill"
        case .theStrategist:   return "brain.head.profile.fill"
        case .theWildCard:     return "bolt.fill"
        case .thePeacemaker:   return "hands.sparkles.fill"
        case .theDramaQueen:   return "flame.fill"
        case .theCompetitor:   return "trophy.fill"
        case .theSweetheart:   return "star.fill"
        case .theComicRelief:  return "face.smiling.fill"
        case .theLeader:       return "megaphone.fill"
        case .theFlirt:        return "sparkles"
        case .theQuietOne:     return "eye.slash.fill"
        case .theOverdog:      return "crown.fill"
        case .theEmotional:    return "drop.fill"
        case .thePhysical:     return "figure.run"
        case .theMystery:      return "eye.fill"
        }
    }

    var color: Color {
        switch self {
        case .theVillain:      return .red
        case .theHero:         return .blue
        case .theUndertdog:    return .orange
        case .theLoveInterest: return .pink
        case .theStrategist:   return .indigo
        case .theWildCard:     return Color(hex: "E85D04")
        case .thePeacemaker:   return .green
        case .theDramaQueen:   return .red
        case .theCompetitor:   return .yellow
        case .theSweetheart:   return .mint
        case .theComicRelief:  return .yellow
        case .theLeader:       return .blue
        case .theFlirt:        return .pink
        case .theQuietOne:     return .gray
        case .theOverdog:      return Color(hex: "FFD700")
        case .theEmotional:    return .cyan
        case .thePhysical:     return .green
        case .theMystery:      return .purple
        }
    }

    var localizedName: String {
        switch self {
        case .theVillain:      return lz("arch_villain")
        case .theHero:         return lz("arch_hero")
        case .theUndertdog:    return lz("arch_underdog")
        case .theLoveInterest: return lz("arch_love_interest")
        case .theStrategist:   return lz("arch_strategist")
        case .theWildCard:     return lz("arch_wild_card")
        case .thePeacemaker:   return lz("arch_peacemaker")
        case .theDramaQueen:   return lz("arch_drama_queen")
        case .theCompetitor:   return lz("arch_competitor")
        case .theSweetheart:   return lz("arch_sweetheart")
        case .theComicRelief:  return lz("arch_comic_relief")
        case .theLeader:       return lz("arch_leader")
        case .theFlirt:        return lz("arch_flirt")
        case .theQuietOne:     return lz("arch_quiet_one")
        case .theOverdog:      return lz("arch_overdog")
        case .theEmotional:    return lz("arch_emotional")
        case .thePhysical:     return lz("arch_physical")
        case .theMystery:      return lz("arch_mystery")
        }
    }
}

// MARK: - Fame Tier
enum FameTier: String, Codable, CaseIterable, Comparable {
    case undiscovered = "Undiscovered"
    case rising       = "Rising"
    case established  = "Established"
    case star         = "Star"
    case megastar     = "Megastar"
    case icon         = "Icon"

    var rank: Int {
        switch self {
        case .undiscovered: return 0
        case .rising:       return 1
        case .established:  return 2
        case .star:         return 3
        case .megastar:     return 4
        case .icon:         return 5
        }
    }

    var color: Color {
        switch self {
        case .undiscovered: return TSTheme.tierUndiscovered
        case .rising:       return TSTheme.tierRising
        case .established:  return TSTheme.tierEstablished
        case .star:         return TSTheme.tierStar
        case .megastar:     return TSTheme.tierMegastar
        case .icon:         return TSTheme.tierIcon
        }
    }

    var icon: String {
        switch self {
        case .undiscovered: return "sparkle"
        case .rising:       return "arrow.up.right"
        case .established:  return "checkmark.seal.fill"
        case .star:         return "star.fill"
        case .megastar:     return "star.circle.fill"
        case .icon:         return "crown.fill"
        }
    }

    static func < (lhs: FameTier, rhs: FameTier) -> Bool {
        lhs.rank < rhs.rank
    }
    var localizedName: String {
        switch self {
        case .undiscovered: return lz("fame_undiscovered")
        case .rising:       return lz("fame_rising")
        case .established:  return lz("fame_established")
        case .star:         return lz("fame_star")
        case .megastar:     return lz("fame_megastar")
        case .icon:         return lz("fame_icon")
        }
    }

}

// MARK: - Visa Status
enum VisaStatus: String, Codable, CaseIterable, Identifiable {
    case citizen       = "Citizen"
    case greenCard     = "Green Card"
    case o1Visa        = "O-1 Visa"
    case h1bVisa       = "H-1B Visa"
    case workPermit    = "Work Permit"
    case touristVisa   = "Tourist Visa"
    case noVisa        = "No Visa Required"
    case pending       = "Visa Pending"

    var id: String { rawValue }
    var icon: String { "passport.fill" }

    var canWorkImmediately: Bool {
        switch self {
        case .citizen, .greenCard, .o1Visa, .h1bVisa, .workPermit, .noVisa: return true
        case .touristVisa, .pending: return false
        }
    }

    var badgeColor: Color { canWorkImmediately ? TSTheme.success : TSTheme.warning }
}

// MARK: - Gender
enum Gender: String, Codable, CaseIterable, Identifiable {
    case male        = "Male"
    case female      = "Female"
    case nonBinary   = "Non-Binary"
    case other       = "Other"
    case preferNotToSay = "Prefer Not to Say"
    var id: String { rawValue }
}

// MARK: - Ethnicity
enum Ethnicity: String, Codable, CaseIterable, Identifiable {
    case caucasian       = "Caucasian"
    case africanAmerican = "African American"
    case latino          = "Latino/Hispanic"
    case asian           = "Asian"
    case middleEastern   = "Middle Eastern"
    case southAsian      = "South Asian"
    case nativeAmerican  = "Native American"
    case pacificIslander = "Pacific Islander"
    case multiracial     = "Multiracial"
    case other           = "Other"
    var id: String { rawValue }
}

// MARK: - Language + Proficiency
enum Language: String, Codable, CaseIterable, Identifiable {
    case english    = "English"
    case spanish    = "Spanish"
    case french     = "French"
    case german     = "German"
    case italian    = "Italian"
    case portuguese = "Portuguese"
    case mandarin   = "Mandarin"
    case japanese   = "Japanese"
    case korean     = "Korean"
    case arabic     = "Arabic"
    case russian    = "Russian"
    case hindi      = "Hindi"
    case turkish    = "Turkish"
    case dutch      = "Dutch"
    case swedish    = "Swedish"

    var id: String { rawValue }
    var flag: String {
        switch self {
        case .english:    return "🇺🇸"
        case .spanish:    return "🇪🇸"
        case .french:     return "🇫🇷"
        case .german:     return "🇩🇪"
        case .italian:    return "🇮🇹"
        case .portuguese: return "🇧🇷"
        case .mandarin:   return "🇨🇳"
        case .japanese:   return "🇯🇵"
        case .korean:     return "🇰🇷"
        case .arabic:     return "🇸🇦"
        case .russian:    return "🇷🇺"
        case .hindi:      return "🇮🇳"
        case .turkish:    return "🇹🇷"
        case .dutch:      return "🇳🇱"
        case .swedish:    return "🇸🇪"
        }
    }
}

enum LanguageProficiency: String, Codable, CaseIterable {
    case native        = "Native"
    case fluent        = "Fluent"
    case conversational = "Conversational"
    case basic         = "Basic"

    var localizedName: String {
        switch self {
        case .native:        return lz("native_lang")
        case .fluent:        return lz("fluent_lang")
        case .conversational: return lz("conversational_lang")
        case .basic:         return lz("basic_lang")
        }
    }
}

// MARK: - Reality Show Skill
enum SkillCategory: String, Codable, CaseIterable, Identifiable {
    case physical      = "Physical & Athletic"
    case performance   = "Performance & Entertainment"
    case social        = "Social & Communication"
    case creative      = "Creative & Artistic"
    case culinary      = "Culinary"
    case outdoor       = "Outdoor & Survival"
    case business      = "Business & Strategy"
    case sports        = "Sports"
    case dancing       = "Dancing"
    case singing       = "Singing"
    case acting        = "Acting"
    case other         = "Other"

    var id: String { rawValue }
    var localizedName: String {
        switch self {
        case .physical:    return lz("skill_physical")
        case .performance: return lz("skill_performance")
        case .social:      return lz("skill_social")
        case .creative:    return lz("skill_creative")
        case .culinary:    return lz("skill_culinary")
        case .outdoor:     return lz("skill_outdoor")
        case .business:    return lz("skill_business")
        case .sports:      return lz("skill_sports")
        case .dancing:     return lz("skill_dancing")
        case .singing:     return lz("skill_singing")
        case .acting:      return lz("skill_acting")
        case .other:       return lz("skill_other")
        }
    }

    var icon: String {
        switch self {
        case .physical:    return "figure.run"
        case .performance: return "theatermasks.fill"
        case .social:      return "bubble.left.and.bubble.right.fill"
        case .creative:    return "paintbrush.fill"
        case .culinary:    return "fork.knife"
        case .outdoor:     return "mountain.2.fill"
        case .business:    return "briefcase.fill"
        case .sports:      return "sportscourt.fill"
        case .dancing:     return "figure.dance"
        case .singing:     return "music.mic"
        case .acting:      return "theatermasks.fill"
        case .other:       return "star.fill"
        }
    }
}

// MARK: - Project Type (kept for work history)
enum ProjectType: String, Codable, CaseIterable, Identifiable {
    case film          = "Film"
    case tvSeries      = "TV Series"
    case realityShow   = "Reality Show"
    case commercial    = "Commercial"
    case musicVideo    = "Music Video"
    case theater       = "Theater"
    case webSeries     = "Web Series"
    case voiceOver     = "Voice Over"
    case shortFilm     = "Short Film"
    case documentary   = "Documentary"
    case podcast       = "Podcast"

    var id: String { rawValue }
    var localizedName: String {
        switch self {
        case .film:        return lz("proj_film")
        case .tvSeries:    return lz("proj_tv")
        case .realityShow: return lz("proj_reality")
        case .commercial:  return lz("proj_commercial")
        case .musicVideo:  return lz("proj_music_video")
        case .theater:     return lz("proj_theater")
        case .webSeries:   return lz("proj_web")
        case .voiceOver:   return lz("proj_voice")
        case .shortFilm:   return lz("proj_short")
        case .documentary: return lz("proj_documentary")
        case .podcast:     return lz("proj_podcast")
        }
    }

    var icon: String {
        switch self {
        case .film:        return "film.fill"
        case .tvSeries:    return "tv.fill"
        case .realityShow: return "eye.fill"
        case .commercial:  return "megaphone.fill"
        case .musicVideo:  return "music.note.tv.fill"
        case .theater:     return "theatermasks.fill"
        case .webSeries:   return "play.rectangle.fill"
        case .voiceOver:   return "waveform.circle.fill"
        case .shortFilm:   return "film.stack.fill"
        case .documentary: return "doc.text.fill"
        case .podcast:     return "mic.fill"
        }
    }
}

// MARK: - Availability
enum AvailabilityStatus: String, Codable, CaseIterable, Identifiable {
    case available     = "Available"
    case busy          = "Currently Filming"
    case limited       = "Limited Availability"
    case unavailable   = "Unavailable"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .available:   return TSTheme.success
        case .busy:        return TSTheme.danger
        case .limited:     return TSTheme.warning
        case .unavailable: return TSTheme.textTertiary
        }
    }

    var icon: String {
        switch self {
        case .available:   return "checkmark.circle.fill"
        case .busy:        return "video.fill"
        case .limited:     return "clock.fill"
        case .unavailable: return "xmark.circle.fill"
        }
    }
    var localizedName: String {
        switch self {
        case .available:   return lz("avail_available")
        case .busy:        return lz("avail_busy")
        case .limited:     return lz("avail_limited")
        case .unavailable: return lz("avail_unavailable")
        }
    }

}

// MARK: - Physical Attributes
enum EyeColor: String, Codable, CaseIterable, Identifiable {
    case brown = "Brown"; case blue = "Blue"; case green = "Green"
    case hazel = "Hazel"; case gray = "Gray"; case amber = "Amber"; case other = "Other"
    var id: String { rawValue }
    var localizedName: String { rawValue }  // eye/hair colors same in EN/ES
}

enum HairColor: String, Codable, CaseIterable, Identifiable {
    case black = "Black"; case brown = "Brown"; case blonde = "Blonde"
    case red = "Red"; case gray = "Gray"; case white = "White"
    case auburn = "Auburn"; case other = "Other"
    var id: String { rawValue }
    var localizedName: String { rawValue }
}

enum BodyType: String, Codable, CaseIterable, Identifiable {
    case slim = "Slim"; case athletic = "Athletic"; case average = "Average"
    case curvy = "Curvy"; case muscular = "Muscular"; case heavyset = "Heavyset"
    var id: String { rawValue }
    var localizedName: String { rawValue }
}

// MARK: - Profile View Entry
struct ProfileViewEntry: Identifiable, Codable {
    var id: String = UUID().uuidString
    var viewerID: String = ""
    var viewerId: String = ""       // alias for ContentView compatibility
    var viewerName: String = ""
    var viewerType: UserType = .producer
    var viewerCompany: String = ""
    var timestamp: Date = Date()
    var viewedAt: Date = Date()     // alias for ContentView compatibility

    init(id: String = UUID().uuidString,
         viewerID: String = "",
         viewerId: String = "",
         viewerName: String = "",
         viewerType: UserType = .producer,
         viewedAt: Date = Date(),
         viewerCompany: String = "",
         timestamp: Date = Date()) {
        self.id = id
        self.viewerID = viewerID.isEmpty ? viewerId : viewerID
        self.viewerId = viewerId.isEmpty ? viewerID : viewerId
        self.viewerName = viewerName
        self.viewerType = viewerType
        self.viewerCompany = viewerCompany
        self.timestamp = timestamp.timeIntervalSince1970 == Date().timeIntervalSince1970 ? viewedAt : timestamp
        self.viewedAt = viewedAt.timeIntervalSince1970 == Date().timeIntervalSince1970 ? timestamp : viewedAt
    }
}

// MARK: - Country Entry
struct CountryEntry: Identifiable {
    var id: String    // ISO code
    var name: String
    var flag: String

    static let all: [CountryEntry] = [
        CountryEntry(id: "TR", name: "Turkey",         flag: "🇹🇷"),
        CountryEntry(id: "US", name: "United States",  flag: "🇺🇸"),
        CountryEntry(id: "GB", name: "United Kingdom", flag: "🇬🇧"),
        CountryEntry(id: "DE", name: "Germany",        flag: "🇩🇪"),
        CountryEntry(id: "FR", name: "France",         flag: "🇫🇷"),
        CountryEntry(id: "IT", name: "Italy",          flag: "🇮🇹"),
        CountryEntry(id: "ES", name: "Spain",          flag: "🇪🇸"),
        CountryEntry(id: "BR", name: "Brazil",         flag: "🇧🇷"),
        CountryEntry(id: "AU", name: "Australia",      flag: "🇦🇺"),
        CountryEntry(id: "CA", name: "Canada",         flag: "🇨🇦"),
        CountryEntry(id: "JP", name: "Japan",          flag: "🇯🇵"),
        CountryEntry(id: "KR", name: "South Korea",    flag: "🇰🇷"),
        CountryEntry(id: "MX", name: "Mexico",         flag: "🇲🇽"),
        CountryEntry(id: "AR", name: "Argentina",      flag: "🇦🇷"),
        CountryEntry(id: "IN", name: "India",          flag: "🇮🇳"),
        CountryEntry(id: "SA", name: "Saudi Arabia",   flag: "🇸🇦"),
        CountryEntry(id: "AE", name: "UAE",            flag: "🇦🇪"),
        CountryEntry(id: "NL", name: "Netherlands",    flag: "🇳🇱"),
        CountryEntry(id: "SE", name: "Sweden",         flag: "🇸🇪"),
        CountryEntry(id: "NO", name: "Norway",         flag: "🇳🇴"),
        CountryEntry(id: "PT", name: "Portugal",       flag: "🇵🇹"),
        CountryEntry(id: "GR", name: "Greece",         flag: "🇬🇷"),
        CountryEntry(id: "PL", name: "Poland",         flag: "🇵🇱"),
        CountryEntry(id: "RU", name: "Russia",         flag: "🇷🇺"),
        CountryEntry(id: "ZA", name: "South Africa",   flag: "🇿🇦"),
        CountryEntry(id: "NG", name: "Nigeria",        flag: "🇳🇬"),
        CountryEntry(id: "EG", name: "Egypt",          flag: "🇪🇬"),
        CountryEntry(id: "TH", name: "Thailand",       flag: "🇹🇭"),
        CountryEntry(id: "ID", name: "Indonesia",      flag: "🇮🇩"),
        CountryEntry(id: "PH", name: "Philippines",    flag: "🇵🇭"),
    ]

    static func find(code: String) -> CountryEntry? {
        all.first { $0.id == code }
    }
}

// MARK: - Visa Entry
struct VisaEntry: Identifiable, Codable {
    var id: String = UUID().uuidString
    var country: String = ""
    var type: String = ""
    var expiryDate: Date?
    var isValid: Bool { guard let exp = expiryDate else { return true }; return exp > Date() }
}

// MARK: - Fitness Level
enum FitnessLevel: String, Codable, CaseIterable, Identifiable {
    case low       = "Low"
    case average   = "Average"
    case fit       = "Fit"
    case athletic  = "Athletic"
    case elite     = "Elite Athlete"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .low:      return "figure.stand"
        case .average:  return "figure.walk"
        case .fit:      return "figure.run"
        case .athletic: return "figure.highintensity.intervaltraining"
        case .elite:    return "trophy.fill"
        }
    }
    var localizedName: String {
        switch self {
        case .low:      return lz("fit_low")
        case .average:  return lz("fit_average")
        case .fit:      return lz("fit_fit")
        case .athletic: return lz("fit_athletic")
        case .elite:    return lz("fit_elite")
        }
    }
}

// MARK: - Union Status (kept for professional profiles)
enum UnionStatus: String, Codable, CaseIterable, Identifiable {
    case nonUnion = "Non-Union"
    case sag      = "SAG-AFTRA"
    case equity   = "Equity"
    case afm      = "AFM"
    case other    = "Other Union"
    var id: String { rawValue }
}

// MARK: - Experience Level
enum ExperienceLevel: String, Codable, CaseIterable, Identifiable {
    case beginner     = "Beginner"
    case emerging     = "Emerging"
    case intermediate = "Intermediate"
    case experienced  = "Experienced"
    case veteran      = "Veteran"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .beginner:     return "leaf.fill"
        case .emerging:     return "arrow.up.right"
        case .intermediate: return "star.leadinghalf.filled"
        case .experienced:  return "star.fill"
        case .veteran:      return "crown.fill"
        }
    }

    var color: Color {
        switch self {
        case .beginner:     return .green
        case .emerging:     return .cyan
        case .intermediate: return .blue
        case .experienced:  return .purple
        case .veteran:      return Color(hex: "FFD700")
        }
    }
}

// MARK: - Media Item Type
enum MediaItemType: String, Codable, CaseIterable, Identifiable {
    case photo    = "Photo"
    case video    = "Video"
    case reel     = "Reel"
    case selfTape = "Self-Tape"
    case headshot = "Headshot"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .photo:    return "photo.fill"
        case .video:    return "video.fill"
        case .reel:     return "film.fill"
        case .selfTape: return "camera.fill"
        case .headshot: return "person.crop.rectangle.fill"
        }
    }
}

// MARK: - Privacy Enums
enum ContactPreference: String, Codable, CaseIterable, Identifiable {
    case anyone        = "Anyone"
    case followersOnly = "Followers Only"
    case nobody        = "Nobody"
    var id: String { rawValue }
}

enum AllowDMFrom: String, Codable, CaseIterable, Identifiable {
    case anyone        = "Anyone"
    case followersOnly = "Followers Only"
    case mutualOnly    = "Mutual Follows Only"
    case nobody        = "Nobody"
    var id: String { rawValue }
}

enum ShowContactTo: String, Codable, CaseIterable, Identifiable {
    case anyone        = "Anyone"
    case followersOnly = "Followers Only"
    case nobody        = "Nobody"
    var id: String { rawValue }
}
