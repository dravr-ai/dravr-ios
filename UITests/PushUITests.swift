// ABOUTME: End-to-end tests of APNs push: a pushed check-in or plan delivered by simctl and tapped open, or answered in place.
// ABOUTME: The push goes through scripts/ci/push-relay.sh; the answer's day and the device's delete are read on the server.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class PushUITests: XCTestCase {
    /// The body of the scripted check-in push: the generic text the platform sends.
    private static let checkInBody = "How are you feeling this morning?"
    private static let secondsPerDay: TimeInterval = 86_400

    /// The athlete's local day, the scripted account living in UTC, as the push names it.
    private static var today: String {
        Date().formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
    }

    /// The check-in push the platform sends for `day`, with the route to the athlete's thread.
    private static func checkInPush(day: String) -> [String: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": checkInBody], "category": "check_in"],
            "dravr": [
                "v": "1", "notification_id": UUID().uuidString.lowercased(), "event": "check_in", "screen": "coach",
                "action": "chat", "id": ScriptedAthlete.personalID, "check_in_date": day,
            ],
        ]
    }

    /// The body of the scripted push about a plan the coach published.
    private static let planBody = "Marc published your plan."

    /// The push the platform sends when a coach publishes the athlete's plan.
    private static var planPush: [String: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": planBody]],
            "dravr": [
                "v": "1", "notification_id": UUID().uuidString.lowercased(), "event": "coach_plan_published",
                "screen": "activities",
            ],
        ]
    }

    /// Signs the athlete in, then lets the app notify: turning the check-in on asks the system once
    /// per install, and the first test to meet the prompt allows it. Returns on home.
    @MainActor
    private func launchAllowingNotifications(_ athlete: ScriptedAthlete) -> XCUIApplication {
        let app = launchApp(.athlete)
        app.waitForAthleteHome()
        app.buttons["Profile and settings"].tap()
        let checkIns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check-ins'")).firstMatch
        XCTAssertTrue(checkIns.waitForExistence(timeout: UITestTimeout.step), "Settings list no check-ins.")
        checkIns.tap()
        let daily = app.buttons["Every morning"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: UITestTimeout.step), "The cadences are not offered.")
        daily.tap()
        waitUntil("The cadence never reached the server.") { athlete.checkIn.routine?.cadence == "daily" }
        NotificationPermission.allow()
        app.closeSettings(from: "Check-ins")
        XCTAssertTrue(app.composer.waitUntilHittable(), "Settings did not close: \(app.debugDescription)")
        return app
    }

    /// The pushed banner that says `body`, as SpringBoard draws it over the app.
    @MainActor
    private func banner(saying body: String = checkInBody) -> XCUIElement {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", body)).firstMatch
        XCTAssertTrue(
            banner.waitForExistence(timeout: UITestTimeout.push),
            "The push never showed: \(springboard.debugDescription)")
        return banner
    }

    /// A check-in push delivered to the simulator, tapped, opens the check-in sheet; signing out
    /// then deletes this install's device on the server.
    @MainActor
    func testATappedCheckInPushOpensTheCheckIn() throws {
        let athlete = try serveAthlete()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchAllowingNotifications(athlete)

        try relay.push(Self.checkInPush(day: Self.today), timeout: UITestTimeout.push)
        banner().tap()

        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The tapped push did not open the check-in: \(app.debugDescription)")
        app.closeSheet(timeout: UITestTimeout.step)
        app.signOut(timeout: UITestTimeout.step)
        waitUntil("Signing out did not delete the device.") { athlete.push.forgotten.count == 1 }
    }

    /// A tapped push about a plan the coach published leaves the conversation for the Plan tab, on
    /// this week.
    @MainActor
    func testATappedPlanPushOpensThePlanTab() throws {
        let athlete = try serveAthlete()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchAllowingNotifications(athlete)
        XCTAssertFalse(app.athleteTab("Plan").isSelected, "The Plan tab is already shown.")

        try relay.push(Self.planPush, timeout: UITestTimeout.push)
        banner(saying: Self.planBody).tap()

        XCTAssertTrue(
            app.navigationBars["Plan"].waitForExistence(timeout: UITestTimeout.step),
            "The tapped push did not open the plan: \(app.debugDescription)")
        XCTAssertTrue(app.athleteTab("Plan").isSelected, "The Plan tab is not the one shown.")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This week'")).firstMatch
                .waitForExistence(timeout: UITestTimeout.step),
            "The plan did not open on this week: \(app.debugDescription)")
    }

    /// « Tired » on the pushed check-in answers from the banner, for the day the push asked about,
    /// without opening the app's sheet.
    @MainActor
    func testTheCheckInActionAnswersForThePushedDay() throws {
        let athlete = try serveAthlete()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchAllowingNotifications(athlete)

        try relay.push(Self.checkInPush(day: Self.today), timeout: UITestTimeout.push)
        // A long press opens the banner on its actions.
        banner().press(forDuration: 1.5)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let tired = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tired'")).firstMatch
        XCTAssertTrue(
            tired.waitForExistence(timeout: UITestTimeout.step),
            "The push offers no answers: \(springboard.debugDescription)")
        tired.tap()

        waitUntil("The action's answer never reached the server.") { athlete.checkIn.answers.count == 1 }
        let sent = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(athlete.checkIn.answers[0].utf8)) as? [String: Any])
        XCTAssertEqual(sent["answer"] as? String, "fatigue")
        XCTAssertEqual(sent["for_date"] as? String, Self.today)
        XCTAssertFalse(app.navigationBars["Check-in"].exists, "A one-tap answer opened the sheet.")
    }

    /// « Tired » on a push about a day that is over is refused `409 stale_check_in`: nothing is
    /// stored, and the athlete is told the answer was not sent because that day is over.
    @MainActor
    func testAStaleCheckInActionTellsTheAthlete() throws {
        let athlete = try serveAthlete()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        _ = launchAllowingNotifications(athlete)
        let yesterday = Date().addingTimeInterval(-Self.secondsPerDay)
            .formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())

        try relay.push(Self.checkInPush(day: yesterday), timeout: UITestTimeout.push)
        banner().press(forDuration: 1.5)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let tired = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tired'")).firstMatch
        XCTAssertTrue(
            tired.waitForExistence(timeout: UITestTimeout.step),
            "The push offers no answers: \(springboard.debugDescription)")
        tired.tap()

        let notice = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "for a day that's over")).firstMatch
        XCTAssertTrue(
            notice.waitForExistence(timeout: UITestTimeout.push),
            "A stale answer was dropped silently: \(springboard.debugDescription)")
        XCTAssertEqual(athlete.checkIn.answers.count, 1, "The stale answer was not sent once.")
        XCTAssertNil(athlete.checkIn.storedAnswer, "A stale answer was stored.")
    }
}
