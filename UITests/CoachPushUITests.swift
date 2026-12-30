// ABOUTME: End-to-end tests of the coach's decision push: tapped, it opens Aujourd'hui; « Approve » decides the version it named.
// ABOUTME: A version saved again since is refused, and the notice that follows names nobody, as anything on a lock screen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachPushUITests: XCTestCase {
    /// The body of the scripted digest push: the count alone, never the athlete.
    private static let digestBody = "1 decision waits on you"

    /// The digest push the platform sends when one proposal waits, naming its athlete and version
    /// in the routing only.
    private static func decisionPush(proposal: String) -> [String: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": digestBody], "category": "coach_decision"],
            "dravr": [
                "v": "1", "notification_id": UUID().uuidString.lowercased(), "event": "coach_digest",
                "screen": "coach", "athlete_user_id": ScriptedCoach.leaID, "proposal": proposal,
            ],
        ]
    }

    /// A push that names a conversation, in the words of the digest's so one banner is looked for.
    private static func conversationPush(_ conversationID: String) -> [String: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": digestBody]],
            "dravr": [
                "v": "1", "notification_id": UUID().uuidString.lowercased(), "event": "coach_message",
                "screen": "coach", "action": "chat", "id": conversationID,
            ],
        ]
    }

    /// The push of a plan the coach's own coach published, which names the web's screen for it.
    private static var publishedPlanPush: [String: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": digestBody]],
            "dravr": [
                "v": "1", "notification_id": UUID().uuidString.lowercased(), "event": "coach_plan_published",
                "screen": "activities",
            ],
        ]
    }

    /// The push that `athleteUserID` changed their own plan, naming them in the routing only.
    private static func ownPlanChangedPush(_ athleteUserID: String) -> [String: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": digestBody]],
            "dravr": [
                "v": "1", "notification_id": UUID().uuidString.lowercased(), "event": "own_plan_changed_coach",
                "athlete_user_id": athleteUserID,
            ],
        ]
    }

    /// Signs the coach in, then lets the app notify: turning their check-in on asks the system once
    /// per install, and the first test to meet the prompt allows it. Returns on Aujourd'hui.
    @MainActor
    private func launchCoachAllowingNotifications(_ coach: ScriptedCoach) -> XCUIApplication {
        let app = launchCoach()
        app.buttons["Profile and settings"].firstMatch.tap()
        let checkIns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check-ins'")).firstMatch
        XCTAssertTrue(checkIns.waitForExistence(timeout: UITestTimeout.step), "Settings list no check-ins.")
        checkIns.tap()
        let daily = app.buttons["Every morning"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: UITestTimeout.step), "The cadences are not offered.")
        auditScreen("Settings, Check-ins, coach", in: app)
        daily.tap()
        waitUntil("The cadence never reached the server.") { coach.checkIn.routine?.cadence == "daily" }
        NotificationPermission.allow()
        app.closeSettings(from: "Check-ins")
        XCTAssertTrue(
            app.coachPage("Athletes").waitUntilHittable(), "Settings did not close: \(app.debugDescription)")
        auditScreen("Coach, Athletes, check-ins on", in: app)
        return app
    }

    /// The pushed banner, as SpringBoard draws it over the app.
    @MainActor
    private func banner() -> XCUIElement {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", Self.digestBody)).firstMatch
        XCTAssertTrue(
            banner.waitForExistence(timeout: UITestTimeout.push),
            "The pushed digest never showed: \(springboard.debugDescription)")
        return banner
    }

    /// Opens the banner on its actions and taps « Approve ».
    @MainActor
    private func approve() {
        banner().press(forDuration: 1.5)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let approve = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Approve'")).firstMatch
        XCTAssertTrue(
            approve.waitForExistence(timeout: UITestTimeout.step),
            "The push offers no decision: \(springboard.debugDescription)")
        approve.tap()
    }

    /// Tapped from « Moi », the push opens the coach's day on « Athlètes »; « Approve » on the next one decides Léa's
    /// proposal with the version the push named, and Aujourd'hui, read again, no longer lists it.
    @MainActor
    func testADecisionPushOpensTodayAndApprovesTheVersionItNamed() throws {
        let coach = try serveCoach()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchCoachAllowingNotifications(coach)
        app.coachPage("Me").tap()
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "Me did not open.")

        try relay.push(Self.decisionPush(proposal: ScriptedCoach.leaProposal), timeout: UITestTimeout.push)
        banner().tap()
        waitFor(
            app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app,
            "The tapped push did not open the coach's day.")
        chooseAthlete(app, "Léa")
        XCTAssertTrue(
            app.buttons["Valider 3 × 8"].waitForExistence(timeout: UITestTimeout.step), "Léa's proposal is not shown.")

        try relay.push(Self.decisionPush(proposal: ScriptedCoach.leaProposal), timeout: UITestTimeout.push)
        let reads = coach.count("GET /api/coach/brief/digest")
        approve()
        waitUntil("« Approve » never reached the server.") {
            coach.bodies(of: "POST", "/api/coach/brief/decisions").contains {
                $0.contains(ScriptedCoach.leaID) && $0.contains("\"validate\"")
                    && $0.contains(ScriptedCoach.leaProposal)
            }
        }
        waitUntil("Aujourd'hui was not read again after the decision.") {
            coach.count("GET /api/coach/brief/digest") > reads
        }
        XCTAssertTrue(
            app.buttons["Valider 3 × 8"].waitForNonExistence(timeout: UITestTimeout.step),
            "Léa's decided proposal stayed on Aujourd'hui: \(app.debugDescription)")
    }

    /// A push naming the coach's own thread opens « Moi », out of an athlete's room too; one naming an
    /// athlete's room opens « Athlètes », and a plan their own coach published opens « Moi ».
    @MainActor
    func testAConversationPushOpensThePageTheConversationIsOn() throws {
        let coach = try serveCoach()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchCoachAllowingNotifications(coach)

        // From inside an athlete's room, which the tap leaves.
        openAthlete(app, "Léa")
        XCTAssertTrue(
            app.navigationBars.buttons["BackButton"].waitForExistence(timeout: UITestTimeout.step), "No room opened.")
        try relay.push(Self.conversationPush(ScriptedCoach.ownThreadID), timeout: UITestTimeout.push)
        banner().tap()
        waitFor(
            app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app,
            "A push about the coach's own thread did not open Me.")
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.briefText).waitUntilHittable(),
            "The bar says Me over another page: \(app.debugDescription)")

        try relay.push(Self.conversationPush(ScriptedCoach.leaRoomID), timeout: UITestTimeout.push)
        banner().tap()
        waitFor(
            app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app,
            "A push about an athlete's room did not open Athletes.")

        try relay.push(Self.publishedPlanPush, timeout: UITestTimeout.push)
        banner().tap()
        waitFor(
            app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app,
            "A plan their own coach published did not open Me.")
    }

    /// A push that an athlete changed their own plan opens that athlete's room over « Athlètes », from
    /// « Moi » too, and the way back leads to the athletes.
    @MainActor
    func testAPushAboutAnAthleteOpensTheirRoom() throws {
        let coach = try serveCoach()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchCoachAllowingNotifications(coach)
        app.coachPage("Me").tap()
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "Me did not open.")

        try relay.push(Self.ownPlanChangedPush(ScriptedCoach.leaID), timeout: UITestTimeout.push)
        banner().tap()
        let back = app.navigationBars.buttons["BackButton"]
        XCTAssertTrue(
            back.waitForExistence(timeout: UITestTimeout.step),
            "The tapped push opened no room: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(containing: "Only you can see this · Léa can't").waitForExistence(timeout: UITestTimeout.step),
            "The room opened is not Léa's: \(app.debugDescription)")
        back.tap()
        waitFor(
            app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app,
            "Léa's room does not lead back to the athletes.")
    }

    /// « Approve » on a push whose version was saved again since is refused `409 proposal_changed`:
    /// nothing is decided, and the notice that says so names nobody.
    @MainActor
    func testAChangedProposalIsRefusedWithANoticeThatNamesNobody() throws {
        let coach = try serveCoach()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        _ = launchCoachAllowingNotifications(coach)

        try relay.push(Self.decisionPush(proposal: "draft-0:1700000000000"), timeout: UITestTimeout.push)
        approve()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let notice = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "changed since this proposal")).firstMatch
        XCTAssertTrue(
            notice.waitForExistence(timeout: UITestTimeout.push),
            "The refusal was dropped silently: \(springboard.debugDescription)")
        XCTAssertFalse(notice.label.contains("Léa"), "The lock-screen notice names the athlete: \(notice.label)")
        XCTAssertEqual(coach.bodies(of: "POST", "/api/coach/brief/decisions").count, 1, "The call was not sent once.")
    }
}
