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

    /// Signs the coach in, then lets the app notify: turning their check-in on asks the system once,
    /// and the test allows it. Returns on Aujourd'hui.
    @MainActor
    private func launchCoachAllowingNotifications(_ coach: ScriptedCoach) -> XCUIApplication {
        addUIInterruptionMonitor(withDescription: "Notifications") { alert in
            guard alert.buttons["Allow"].exists else {
                return false
            }
            alert.buttons["Allow"].tap()
            return true
        }
        let app = launchCoach()
        app.buttons["Profile and settings"].firstMatch.tap()
        let checkIns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check-ins'")).firstMatch
        XCTAssertTrue(checkIns.waitForExistence(timeout: UITestTimeout.step), "Settings list no check-ins.")
        checkIns.tap()
        let daily = app.buttons["Every morning"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: UITestTimeout.step), "The cadences are not offered.")
        daily.tap()
        waitUntil("The cadence never reached the server.") { coach.checkIn.routine?.cadence == "daily" }
        // The interruption monitor runs on the next interaction with the app.
        app.tap()
        app.closeSheet(timeout: UITestTimeout.step)
        XCTAssertTrue(
            app.tabBars.buttons["Athletes"].waitForExistence(timeout: UITestTimeout.step), "Settings did not close.")
        return app
    }

    /// The pushed banner, as SpringBoard draws it over the app.
    @MainActor
    private func banner() -> XCUIElement {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", Self.digestBody)).firstMatch
        XCTAssertTrue(
            banner.waitForExistence(timeout: UITestTimeout.step),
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

    /// Tapped from Athlètes, the push opens Aujourd'hui; « Approve » on the next one decides Léa's
    /// proposal with the version the push named, and Aujourd'hui, read again, no longer lists it.
    @MainActor
    func testADecisionPushOpensTodayAndApprovesTheVersionItNamed() throws {
        let coach = try serveCoach()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchCoachAllowingNotifications(coach)
        defer { app.signOut(timeout: UITestTimeout.step) }
        app.tabBars.buttons["Athletes"].tap()

        try relay.push(Self.decisionPush(proposal: ScriptedCoach.leaProposal), timeout: UITestTimeout.step)
        banner().tap()
        XCTAssertTrue(
            app.navigationBars["Today"].waitForExistence(timeout: UITestTimeout.step),
            "The tapped push did not open Aujourd'hui: \(app.debugDescription)")

        try relay.push(Self.decisionPush(proposal: ScriptedCoach.leaProposal), timeout: UITestTimeout.step)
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

    /// « Approve » on a push whose version was saved again since is refused `409 proposal_changed`:
    /// nothing is decided, and the notice that says so names nobody.
    @MainActor
    func testAChangedProposalIsRefusedWithANoticeThatNamesNobody() throws {
        let coach = try serveCoach()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchCoachAllowingNotifications(coach)
        defer { app.signOut(timeout: UITestTimeout.step) }

        try relay.push(Self.decisionPush(proposal: "draft-0:1700000000000"), timeout: UITestTimeout.step)
        approve()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let notice = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "changed since this proposal")).firstMatch
        XCTAssertTrue(
            notice.waitForExistence(timeout: UITestTimeout.step),
            "The refusal was dropped silently: \(springboard.debugDescription)")
        XCTAssertFalse(notice.label.contains("Léa"), "The lock-screen notice names the athlete: \(notice.label)")
        XCTAssertEqual(coach.bodies(of: "POST", "/api/coach/brief/decisions").count, 1, "The call was not sent once.")
    }
}
