// TalentSourceTests.swift
// TalentSource — Unit Tests

import XCTest
@testable import TalentSource

final class TalentProfileTests: XCTestCase {

    // MARK: - Computed Properties

    func testFullNameWithStageName() {
        var p = TalentProfile()
        p.firstName = "John"
        p.lastName = "Doe"
        p.stageName = "JD Star"
        XCTAssertEqual(p.fullName, "JD Star")
    }

    func testFullNameWithoutStageName() {
        var p = TalentProfile()
        p.firstName = "John"
        p.lastName = "Doe"
        XCTAssertEqual(p.fullName, "John Doe")
    }

    func testAvatarInitials() {
        var p = TalentProfile()
        p.firstName = "Jane"
        p.lastName = "Doe"
        XCTAssertEqual(p.avatarInitials, "JD")
    }

    func testAvatarInitialsSingleName() {
        var p = TalentProfile()
        p.firstName = "Madonna"
        p.lastName = ""
        p.stageName = "Madonna"
        XCTAssertEqual(p.avatarInitials, "M")
    }

    func testAgeCalculation() {
        var p = TalentProfile()
        let calendar = Calendar.current
        p.dateOfBirth = calendar.date(byAdding: .year, value: -25, to: Date()) ?? Date()
        XCTAssertEqual(p.age, 25)
    }

    func testHeightFormatted() {
        var p = TalentProfile()
        p.heightCm = 183
        XCTAssertTrue(p.heightFormatted.contains("183cm"))
        XCTAssertTrue(p.heightFormatted.contains("6'"))
    }

    func testPrimaryArchetype() {
        var p = TalentProfile()
        p.archetypes = [.theHero, .theVillain]
        XCTAssertEqual(p.primaryArchetype, .theHero)
    }

    func testPrimaryArchetypeNil() {
        let p = TalentProfile()
        XCTAssertNil(p.primaryArchetype)
    }

    // MARK: - Handle Validation

    func testHandleDefaultEmpty() {
        let p = TalentProfile()
        XCTAssertEqual(p.handle, "")
    }

    func testHandleAssignment() {
        var p = TalentProfile()
        p.handle = "john_doe"
        XCTAssertEqual(p.handle, "john_doe")
    }

    // MARK: - New Fields Defaults

    func testNewFieldsDefaults() {
        let p = TalentProfile()
        XCTAssertEqual(p.followersCount, 0)
        XCTAssertEqual(p.followingCount, 0)
        XCTAssertEqual(p.savesCount, 0)
        XCTAssertEqual(p.profileViews30d, 0)
        XCTAssertTrue(p.searchIndex.isEmpty)
        XCTAssertTrue(p.mediaItems.isEmpty)
        XCTAssertEqual(p.experienceLevel, .beginner)
        XCTAssertEqual(p.hairLength, "")
        XCTAssertEqual(p.skinTone, "")
        XCTAssertNil(p.coverPhotoURL)
        XCTAssertNil(p.pronouns)
    }

    func testAvailabilityInfoDefaults() {
        let info = AvailabilityInfo()
        XCTAssertEqual(info.status, .available)
        XCTAssertEqual(info.notes, "")
        XCTAssertTrue(info.travelReady)
        XCTAssertFalse(info.passportReady)
    }

    func testMediaItemDefaults() {
        let item = MediaItem()
        XCTAssertEqual(item.type, .photo)
        XCTAssertEqual(item.url, "")
        XCTAssertNil(item.thumbnailURL)
        XCTAssertEqual(item.caption, "")
        XCTAssertFalse(item.isPrimary)
    }

    func testVerificationBadgeDefaults() {
        let badge = VerificationBadge()
        XCTAssertEqual(badge.type, "identity")
        XCTAssertEqual(badge.issuedBy, "")
        XCTAssertNil(badge.expiresAt)
    }

    func testWorkHistoryEntryNewFields() {
        var entry = WorkHistoryEntry(showName: "Test Show")
        XCTAssertFalse(entry.isPinned)
        XCTAssertNil(entry.mediaURL)
        entry.isPinned = true
        entry.mediaURL = "https://example.com/clip.mp4"
        XCTAssertTrue(entry.isPinned)
        XCTAssertEqual(entry.mediaURL, "https://example.com/clip.mp4")
    }

    // MARK: - Privacy Profile

    func testTalentProfilePrivateDefaults() {
        let priv = TalentProfilePrivate()
        XCTAssertEqual(priv.contactPreference, .followersOnly)
        XCTAssertEqual(priv.legalName, "")
        XCTAssertFalse(priv.passportHeld)
        XCTAssertFalse(priv.workPermitHeld)
        XCTAssertTrue(priv.blockedUserIDs.isEmpty)
        XCTAssertFalse(priv.showAgeExact)
        XCTAssertEqual(priv.allowDMFrom, .followersOnly)
        XCTAssertEqual(priv.showContactTo, .nobody)
    }

    // MARK: - Questionnaire Models

    func testCastingQuestionDefaults() {
        let q = CastingQuestion()
        XCTAssertFalse(q.text.isEmpty == false) // text is empty by default
        XCTAssertFalse(q.isRequired)
    }

    func testQuestionnaireAnswerConstruction() {
        let answer = QuestionnaireAnswer(
            questionID: "q1",
            questionText: "Why do you want to be on this show?",
            answer: "Because I'm amazing."
        )
        XCTAssertEqual(answer.questionID, "q1")
        XCTAssertEqual(answer.questionText, "Why do you want to be on this show?")
        XCTAssertEqual(answer.answer, "Because I'm amazing.")
    }

    // MARK: - Application Status

    func testApplicationStatusValues() {
        let statuses: [CastingApplication.ApplicationStatus] = [
            .pending, .viewed, .shortlisted, .accepted, .rejected, .withdrawn
        ]
        XCTAssertEqual(statuses.count, 6)

        // Each status has an icon and color
        for status in statuses {
            XCTAssertFalse(status.icon.isEmpty)
            XCTAssertFalse(status.localizedName.isEmpty)
        }
    }

    func testWithdrawnStatus() {
        var app = CastingApplication(
            castingCallID: "c1",
            castingCallTitle: "Show X",
            producerID: "p1",
            producerName: "Producer A",
            talentID: "t1",
            talentName: "Talent B"
        )
        app.status = .withdrawn
        XCTAssertEqual(app.status.rawValue, "Withdrawn")
        XCTAssertEqual(app.status.icon, "arrow.uturn.backward")
    }

    func testAcceptedStatus() {
        var app = CastingApplication(
            castingCallID: "c1",
            castingCallTitle: "Show X",
            producerID: "p1",
            producerName: "Producer A",
            talentID: "t1",
            talentName: "Talent B"
        )
        app.status = .accepted
        XCTAssertEqual(app.status.rawValue, "Accepted")
        XCTAssertEqual(app.status.icon, "checkmark.circle.fill")
    }

    // MARK: - Enums

    func testExperienceLevelAllCases() {
        let cases = ExperienceLevel.allCases
        XCTAssertEqual(cases.count, 5)
        XCTAssertEqual(cases.first, .beginner)
        XCTAssertEqual(cases.last, .veteran)
    }

    func testMediaItemTypeAllCases() {
        let cases = MediaItemType.allCases
        XCTAssertEqual(cases.count, 5)
        XCTAssertTrue(cases.contains(.selfTape))
        XCTAssertTrue(cases.contains(.headshot))
    }

    func testAllowDMFromAllCases() {
        let cases = AllowDMFrom.allCases
        XCTAssertEqual(cases.count, 4)
        XCTAssertTrue(cases.contains(.anyone))
        XCTAssertTrue(cases.contains(.nobody))
    }

    func testContactPreferenceAllCases() {
        let cases = ContactPreference.allCases
        XCTAssertEqual(cases.count, 3)
    }

    func testShowContactToAllCases() {
        let cases = ShowContactTo.allCases
        XCTAssertEqual(cases.count, 3)
    }

    // MARK: - Casting Call Questions

    func testCastingCallQuestionsDefault() {
        let call = CastingCall()
        XCTAssertTrue(call.questions.isEmpty)
    }

    func testCastingCallWithQuestions() {
        var call = CastingCall()
        call.questions = [
            CastingQuestion(text: "Why this show?", isRequired: true),
            CastingQuestion(text: "Special skills?", isRequired: false)
        ]
        XCTAssertEqual(call.questions.count, 2)
        XCTAssertTrue(call.questions[0].isRequired)
        XCTAssertFalse(call.questions[1].isRequired)
    }

    // MARK: - Application with Questionnaire Answers

    func testApplicationWithAnswers() {
        var app = CastingApplication(
            castingCallID: "c1",
            castingCallTitle: "Big Show",
            producerID: "p1",
            producerName: "Producer",
            talentID: "t1",
            talentName: "Talent"
        )
        app.questionnaireAnswers = [
            QuestionnaireAnswer(questionID: "q1", questionText: "Why?", answer: "Because."),
            QuestionnaireAnswer(questionID: "q2", questionText: "How?", answer: "Like this.")
        ]
        XCTAssertEqual(app.questionnaireAnswers.count, 2)
        XCTAssertEqual(app.questionnaireAnswers[0].answer, "Because.")
    }

    // MARK: - Onboarding Step

    func testOnboardingStepCount() {
        XCTAssertEqual(OnboardingStep.allCases.count, 7)
    }

    func testOnboardingStepOrder() {
        XCTAssertEqual(OnboardingStep.basicInfo.rawValue, 0)
        XCTAssertEqual(OnboardingStep.physicalDetails.rawValue, 1)
        XCTAssertEqual(OnboardingStep.skills.rawValue, 2)
        XCTAssertEqual(OnboardingStep.projectTypes.rawValue, 3)
        XCTAssertEqual(OnboardingStep.mediaUpload.rawValue, 4)
        XCTAssertEqual(OnboardingStep.handle.rawValue, 5)
        XCTAssertEqual(OnboardingStep.review.rawValue, 6)
    }

    func testOnboardingStepTitles() {
        XCTAssertEqual(OnboardingStep.handle.title, "Your Handle")
        XCTAssertEqual(OnboardingStep.handle.subtitle, "Pick a unique @username")
        XCTAssertEqual(OnboardingStep.handle.icon, "at")
    }

    // MARK: - Codable Round-Trip

    func testTalentProfileCodable() throws {
        var p = TalentProfile()
        p.firstName = "Test"
        p.lastName = "User"
        p.handle = "test_user"
        p.followersCount = 42
        p.followingCount = 10
        p.savesCount = 5
        p.experienceLevel = .intermediate
        p.mediaItems = [MediaItem(type: .headshot, url: "https://example.com/photo.jpg", isPrimary: true)]
        p.availabilityInfo = AvailabilityInfo(status: .available, notes: "Ready to go", travelReady: true, passportReady: true)

        let data = try JSONEncoder().encode(p)
        let decoded = try JSONDecoder().decode(TalentProfile.self, from: data)

        XCTAssertEqual(decoded.firstName, "Test")
        XCTAssertEqual(decoded.handle, "test_user")
        XCTAssertEqual(decoded.followersCount, 42)
        XCTAssertEqual(decoded.experienceLevel, .intermediate)
        XCTAssertEqual(decoded.mediaItems.count, 1)
        XCTAssertEqual(decoded.mediaItems.first?.type, .headshot)
        XCTAssertTrue(decoded.availabilityInfo.passportReady)
    }

    func testTalentProfilePrivateCodable() throws {
        var priv = TalentProfilePrivate()
        priv.allowDMFrom = .mutualOnly
        priv.blockedUserIDs = ["user1", "user2"]
        priv.showAgeExact = true
        priv.legalName = "John Smith"

        let data = try JSONEncoder().encode(priv)
        let decoded = try JSONDecoder().decode(TalentProfilePrivate.self, from: data)

        XCTAssertEqual(decoded.allowDMFrom, .mutualOnly)
        XCTAssertEqual(decoded.blockedUserIDs, ["user1", "user2"])
        XCTAssertTrue(decoded.showAgeExact)
        XCTAssertEqual(decoded.legalName, "John Smith")
    }

    func testQuestionnaireAnswerCodable() throws {
        let answer = QuestionnaireAnswer(
            questionID: "q1",
            questionText: "Tell us about yourself",
            answer: "I love adventure"
        )
        let data = try JSONEncoder().encode(answer)
        let decoded = try JSONDecoder().decode(QuestionnaireAnswer.self, from: data)
        XCTAssertEqual(decoded.questionID, "q1")
        XCTAssertEqual(decoded.answer, "I love adventure")
    }

    // MARK: - Daily Metric Codable

    func testDailyMetricCodable() throws {
        var metric = DailyMetric()
        metric.dateString = "2026-03-01"
        metric.profileViews = 42
        metric.saves = 7
        metric.followsGained = 3
        metric.discoveryImpressions = 100
        metric.castingViews = 15
        metric.invitesSent = 5

        let data = try JSONEncoder().encode(metric)
        let decoded = try JSONDecoder().decode(DailyMetric.self, from: data)
        XCTAssertEqual(decoded.dateString, "2026-03-01")
        XCTAssertEqual(decoded.profileViews, 42)
        XCTAssertEqual(decoded.saves, 7)
        XCTAssertEqual(decoded.followsGained, 3)
        XCTAssertEqual(decoded.discoveryImpressions, 100)
        XCTAssertEqual(decoded.castingViews, 15)
        XCTAssertEqual(decoded.invitesSent, 5)
        XCTAssertEqual(decoded.id, "2026-03-01")
    }

    func testDailyMetricParsedDate() {
        var metric = DailyMetric()
        metric.dateString = "2026-03-01"
        let parsed = metric.parsedDate
        let calendar = Calendar.current
        XCTAssertEqual(calendar.component(.year, from: parsed), 2026)
        XCTAssertEqual(calendar.component(.month, from: parsed), 3)
        XCTAssertEqual(calendar.component(.day, from: parsed), 1)
    }
}
