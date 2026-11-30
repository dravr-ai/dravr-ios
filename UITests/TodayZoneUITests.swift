// ABOUTME: End-to-end tests of Today in the account's own time zone, a day ahead of the device's, and of its day turning.
// ABOUTME: Also a plan body the server broke, which reads as a failure and never as "no plan".
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class TodayZoneUITests: XCTestCase {
    /// The account's zone. Honolulu keeps no daylight time, nor does the device's below, so the
    /// two are always a day apart.
    private static let accountZone = TimeZone(identifier: "Pacific/Honolulu") ?? .gmt
    /// The device's zone, 24 hours ahead of the account's: the device's today is always the
    /// account's tomorrow.
    private static let deviceZone = "Pacific/Kiritimati"

    /// With the device a day ahead of the account, the strip, the sheet and the week read the
    /// account's today, not the device's. When the server's today turns (the account's midnight
    /// passed), the app's return to the foreground reads the new day on the strip and the week,
    /// even when that day opens another week.
    @MainActor
    func testTodayFollowsTheAccountZoneAndTurnsWithItsDay() throws {
        let athlete = try serveAthlete()
        athlete.setPlan(.zoned(Self.accountZone))
        let app = XCUIApplication.english()
        app.launchEnvironment["TZ"] = Self.deviceZone
        app.launch()
        app.signInThroughHostedPage()
        defer { signOut(app) }

        let today = ZonedWeek(zone: Self.accountZone, dayOffset: 0).today
        let strip = stripButton(app)
        XCTAssertTrue(strip.waitForExistence(timeout: UITestTimeout.launch), "The Today strip never appeared.")
        waitForStrip(strip, naming: ScriptedAthlete.sessionToday, "the account's today")
        XCTAssertFalse(
            strip.label.contains(ScriptedAthlete.sessionTomorrow),
            "The strip reads the device's today, a day ahead of the account's: \(strip.label)")

        strip.tap()
        XCTAssertTrue(
            app.element(containing: "Coming up: \(ScriptedAthlete.sessionToday)").waitForExistence(
                timeout: UITestTimeout.step),
            "The sheet does not list the account's session for today: \(app.debugDescription)")
        assertWeekMarksToday(app, on: today, session: ScriptedAthlete.sessionToday)
        closeSheet(app)

        athlete.turnTheDay()
        app.leaveAndReturn()
        waitForStrip(stripButton(app), naming: ScriptedAthlete.sessionTomorrow, "the account's new day")
        stripButton(app).tap()
        assertWeekMarksToday(app, on: today.adding(1), session: ScriptedAthlete.sessionTomorrow)
        let mondays = athlete.queries(of: "/api/me/calendar").compactMap { $0["from"] }
        XCTAssertTrue(
            mondays.contains(ZonedWeek(zone: Self.accountZone, dayOffset: 1).monday(of: today.adding(1)).text),
            "The week holding the account's new day was never read: \(mondays)")
        closeSheet(app)
    }

    /// A training-plan body without its `plan` key is a broken answer: the strip says the plan
    /// could not be loaded, never "No plan yet". Once the server answers properly, the next
    /// return to the app reads the athlete as having no plan.
    @MainActor
    func testABrokenPlanBodyReadsAsAFailureNotAsNoPlan() throws {
        let athlete = try serveAthlete()
        athlete.setPlan(.broken)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { signOut(app) }

        let failed = app.buttons["Today: Your plan couldn't be loaded. Open Today."]
        XCTAssertTrue(
            failed.waitForExistence(timeout: UITestTimeout.launch),
            "A broken plan body is not read as a failure: \(app.debugDescription)")
        XCTAssertFalse(app.buttons["Today: No plan yet. Open Today."].exists, "A broken body reads as no plan.")

        athlete.setPlan(.none)
        app.leaveAndReturn()
        XCTAssertTrue(
            app.buttons["Today: No plan yet. Open Today."].waitForExistence(timeout: UITestTimeout.step),
            "The server's answer after the failure is not read: \(app.debugDescription)")
    }

    // MARK: - Steps

    @MainActor
    private func stripButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
    }

    /// Waits until the strip names `session`.
    @MainActor
    private func waitForStrip(_ strip: XCUIElement, naming session: String, _ day: String) {
        let named = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label BEGINSWITH %@", "Today: \(session)"), object: strip)
        XCTAssertEqual(
            XCTWaiter.wait(for: [named], timeout: UITestTimeout.step), .completed,
            "The strip does not name \(day)'s session (\(session)): \(strip.label)")
    }

    /// Switches the open sheet to the week and checks that the row marked Today is `day`, with
    /// `session` on it.
    @MainActor
    private func assertWeekMarksToday(_ app: XCUIApplication, on day: Day, session: String) {
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: UITestTimeout.step), "The sheet has no Week option.")
        week.tap()
        let heading = Self.rowDate(day)
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "\(heading), Today")
        ).firstMatch
        XCTAssertTrue(
            row.waitForExistence(timeout: UITestTimeout.step),
            "The week does not mark \(heading) as today: \(app.debugDescription)")
        XCTAssertTrue(row.label.contains(session), "Today's row of the week does not list \(session): \(row.label)")
        XCTAssertEqual(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', Today,'")).count, 1,
            "More than one day of the week is marked today.")
    }

    /// The week row's date as the app writes it in English: "Sunday, November 29".
    private static func rowDate(_ day: Day) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: Locale(identifier: "en_US"))
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return day.date.formatted(style.weekday(.wide).month(.wide).day())
    }

    @MainActor
    private func closeSheet(_ app: XCUIApplication) {
        for name in ["Done", "Close"] where app.buttons[name].firstMatch.exists {
            app.buttons[name].firstMatch.tap()
            _ = app.buttons[name].firstMatch.waitForNonExistence(timeout: UITestTimeout.step)
            return
        }
    }

    @MainActor
    private func signOut(_ app: XCUIApplication) {
        closeSheet(app)
        app.signOut(timeout: UITestTimeout.step)
    }
}
