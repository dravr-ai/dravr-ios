// ABOUTME: End-to-end tests of what Today says about the day the server shows: tomorrow in the evening, a rest day, a failed sync.
// ABOUTME: And that a day nothing changed on is read again with the entity tag it was given, never in full.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class TodayStatesUITests: XCTestCase {
    /// The account's zone: UTC, so the account's civil days are the real date's.
    private static let accountZone = TimeZone.gmt

    /// Signs the scripted athlete in with `plan`, steered by `steer` before the app launches.
    @MainActor
    private func launch(
        plan: ScriptedAthlete.PlanAnswer, steer: (ScriptedAthlete) -> Void = { _ in }
    ) throws -> (XCUIApplication, ScriptedAthlete) {
        let athlete = try serveAthlete()
        athlete.setPlan(plan)
        steer(athlete)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        addTeardownBlock { @MainActor in
            app.closeSheet(timeout: UITestTimeout.step)
            app.signOut(timeout: UITestTimeout.step)
        }
        return (app, athlete)
    }

    @MainActor
    private func strip(_ app: XCUIApplication, beginningWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// In the evening the server shows tomorrow, and the strip, the sheet and the sentence say so;
    /// the day the server then turns back to today is read when the app returns.
    @MainActor
    func testTheEveningShowsTomorrowAndTheMorningShowsTodayAgain() throws {
        let (app, athlete) = try launch(plan: .zoned(Self.accountZone)) { $0.setEvening(true) }
        let tomorrow = ZonedWeek(zone: Self.accountZone, dayOffset: 0).today.adding(1)
        let weekday = Self.weekday(of: tomorrow)

        let evening = strip(app, beginningWith: "Tomorrow, \(weekday): \(ScriptedAthlete.sessionTomorrow)")
        XCTAssertTrue(
            evening.waitForExistence(timeout: UITestTimeout.launch),
            "The strip does not name tomorrow's session: \(app.debugDescription)")
        XCTAssertTrue(evening.label.hasSuffix("Open the plan."), "Tomorrow's strip opens the plan: \(evening.label)")

        evening.tap()
        XCTAssertTrue(
            app.staticTexts["Tomorrow · \(weekday)"].waitForExistence(timeout: UITestTimeout.step),
            "The sheet does not head the day as tomorrow: \(app.debugDescription)")
        XCTAssertFalse(
            app.element(containing: "Done: Morning ride").exists, "Tomorrow lists a ride recorded today.")
        app.closeSheet(timeout: UITestTimeout.step)

        athlete.setEvening(false)
        app.leaveAndReturn()
        XCTAssertTrue(
            strip(app, beginningWith: "Today: \(ScriptedAthlete.sessionToday)").waitForExistence(
                timeout: UITestTimeout.step),
            "The strip does not turn back to today: \(app.debugDescription)")
    }

    /// A day that did not change is asked for again with its tag and read as unchanged: the strip
    /// keeps its line, and the server is asked, not told.
    @MainActor
    func testAnUnchangedDayIsRevalidatedWithItsTag() throws {
        let (app, athlete) = try launch(plan: .zoned(Self.accountZone))
        XCTAssertTrue(
            strip(app, beginningWith: "Today: \(ScriptedAthlete.sessionToday)").waitForExistence(
                timeout: UITestTimeout.launch), "The strip never named today's session.")

        app.leaveAndReturn()

        waitUntil("The day was not read again when the app returned.") { athlete.todayTags().count >= 2 }
        let tags = athlete.todayTags()
        XCTAssertNil(tags[0], "The first read held a tag.")
        XCTAssertNotNil(tags[1], "The second read did not send the tag it was given.")
        XCTAssertTrue(
            strip(app, beginningWith: "Today: \(ScriptedAthlete.sessionToday)").exists,
            "A day the server said had not changed emptied the strip.")
    }

    /// A day the plan keeps free reads as rest, once, and draws no session.
    @MainActor
    func testARestDayReadsAsRest() throws {
        let (app, _) = try launch(plan: .rest(Self.accountZone))

        let rest = strip(app, beginningWith: "Today: Rest. Open Today.")
        XCTAssertTrue(rest.waitForExistence(timeout: UITestTimeout.launch), "The strip does not say rest.")
        rest.tap()
        XCTAssertTrue(
            app.element("Rest").waitForExistence(timeout: UITestTimeout.step), "The sheet does not say rest.")
        XCTAssertFalse(app.element(containing: "Structure:").exists, "A rest day draws a session's structure.")
        XCTAssertFalse(app.element(containing: "Coming up").exists, "A rest day lists a session to come.")
    }

    /// A provider refresh that failed puts a warning on the strip, spoken beside its sentence, and
    /// the sheet says which provider and when it last synced.
    @MainActor
    func testAFailedSyncIsOnTheStripAndTheSheet() throws {
        let (app, _) = try launch(plan: .zoned(Self.accountZone)) { $0.setSyncFailed(true) }

        let strip = strip(app, beginningWith: "Today: \(ScriptedAthlete.sessionToday)")
        XCTAssertTrue(strip.waitForExistence(timeout: UITestTimeout.launch), "The strip never appeared.")
        // The value is waited for, not read once: run 48834128458 read "" as the value of a strip
        // whose recording already showed the warning dot, drawn from the same state as its value.
        let failed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Garmin Connect didn't sync"), object: strip)
        XCTAssertEqual(
            XCTWaiter.wait(for: [failed], timeout: UITestTimeout.step), .completed,
            "The strip does not say the sync failed: \(String(describing: strip.value)) \(app.debugDescription)")

        strip.tap()
        XCTAssertTrue(
            app.element(containing: "Garmin Connect couldn't refresh. Last synced").waitForExistence(
                timeout: UITestTimeout.step),
            "The sheet does not say which provider failed: \(app.debugDescription)")
    }

    // MARK: - Steps

    /// The weekday of `day` as the app words it in English.
    private static func weekday(of day: Day) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: Locale(identifier: "en_US"))
        style.timeZone = TimeZone.gmt
        return day.date.formatted(style.weekday(.wide))
    }

}
