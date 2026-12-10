// ABOUTME: End-to-end tests of APNs push: a pushed check-in delivered by simctl, tapped open, answered from its action.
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

    /// Signs the athlete in, then lets the app notify: turning the check-in on asks the system once,
    /// and the test allows it. Returns on home.
    @MainActor
    private func launchAllowingNotifications(_ athlete: ScriptedAthlete) -> XCUIApplication {
        addUIInterruptionMonitor(withDescription: "Notifications") { alert in
            guard alert.buttons["Allow"].exists else {
                return false
            }
            alert.buttons["Allow"].tap()
            return true
        }
        let app = XCUIApplication.english()
        app.launch()
        if app.buttons["Sign in"].waitForExistence(timeout: 5) {
            app.signInThroughHostedPage()
        }
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Home never opened.")
        app.buttons["Profile and settings"].tap()
        let checkIns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check-ins'")).firstMatch
        XCTAssertTrue(checkIns.waitForExistence(timeout: UITestTimeout.step), "Settings list no check-ins.")
        checkIns.tap()
        let daily = app.buttons["Every morning"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: UITestTimeout.step), "The cadences are not offered.")
        daily.tap()
        waitUntil("The cadence never reached the server.") { athlete.checkIn.routine?.cadence == "daily" }
        // The interruption monitor runs on the next interaction with the app.
        app.tap()
        app.closeSheet(timeout: UITestTimeout.step)
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.step), "Settings did not close.")
        return app
    }

    /// The pushed banner, as SpringBoard draws it over the app.
    @MainActor
    private func banner() -> XCUIElement {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", Self.checkInBody)).firstMatch
        XCTAssertTrue(
            banner.waitForExistence(timeout: UITestTimeout.step),
            "The pushed check-in never showed: \(springboard.debugDescription)")
        return banner
    }

    /// A check-in push delivered to the simulator, tapped, opens the check-in sheet; signing out
    /// then deletes this install's device on the server.
    @MainActor
    func testATappedCheckInPushOpensTheCheckIn() throws {
        let athlete = try serveAthlete()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchAllowingNotifications(athlete)

        try relay.push(Self.checkInPush(day: Self.today), timeout: UITestTimeout.step)
        banner().tap()

        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The tapped push did not open the check-in: \(app.debugDescription)")
        app.closeSheet(timeout: UITestTimeout.step)
        app.signOut(timeout: UITestTimeout.step)
        waitUntil("Signing out did not delete the device.") { athlete.push.forgotten.count == 1 }
    }

    /// « Tired » on the pushed check-in answers from the banner, for the day the push asked about,
    /// without opening the app's sheet.
    @MainActor
    func testTheCheckInActionAnswersForThePushedDay() throws {
        let athlete = try serveAthlete()
        let relay = try PushRelay(bundle: Bundle(for: Self.self))
        let app = launchAllowingNotifications(athlete)
        defer { app.signOut(timeout: UITestTimeout.step) }

        try relay.push(Self.checkInPush(day: Self.today), timeout: UITestTimeout.step)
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
        let app = launchAllowingNotifications(athlete)
        defer { app.signOut(timeout: UITestTimeout.step) }
        let yesterday = Date().addingTimeInterval(-Self.secondsPerDay)
            .formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())

        try relay.push(Self.checkInPush(day: yesterday), timeout: UITestTimeout.step)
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
            notice.waitForExistence(timeout: UITestTimeout.step),
            "A stale answer was dropped silently: \(springboard.debugDescription)")
        XCTAssertEqual(athlete.checkIn.answers.count, 1, "The stale answer was not sent once.")
        XCTAssertNil(athlete.checkIn.storedAnswer, "A stale answer was stored.")
    }
}
