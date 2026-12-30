// ABOUTME: End-to-end tests of the athlete changing their own plan from the week and from Today: a session opened, moved and put back, rewritten, and made a rest day.
// ABOUTME: The scripted athlete applies each write, so the week read after it shows what the server holds.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class PlanEditUITests: XCTestCase {
    /// The account's zone: UTC, so the account's civil days are the real date's.
    private static let accountZone = TimeZone.gmt
    private static let largestText = [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    private var server: ScriptedServer?

    override func tearDown() {
        server?.stop()
        server = nil
        super.tearDown()
    }

    /// Today's session opens from the week, moves to tomorrow, and Undo brings it back.
    @MainActor
    func testASessionMovesAndComesBack() throws {
        let (app, athlete) = try openWeek()
        openToday(app)
        auditScreen("A planned session", in: app)

        let today = ZonedWeek(zone: Self.accountZone, dayOffset: 0).today
        pick(today.adding(1), after: today, in: app)
        let move = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Move to '")).firstMatch
        XCTAssertTrue(move.waitUntilHittable(), "Another day offers no move: \(app.debugDescription)")
        move.tap()

        let moved = app.element(containing: "\(ScriptedAthlete.sessionToday) moved to ")
        XCTAssertTrue(
            moved.waitForExistence(timeout: UITestTimeout.step), "The move is not said: \(app.debugDescription)")
        let path = "/api/me/plan/days/\(today.text)/0/move"
        XCTAssertTrue(
            athlete.bodies(of: "POST", path).contains { $0.contains(today.adding(1).text) && $0.contains("sheet") },
            "The move did not reach the server.")
        auditScreen("Week, a session moved", in: app)

        app.buttons["Undo"].tap()
        XCTAssertTrue(moved.waitForNonExistence(timeout: UITestTimeout.step), "Undo left the move said.")
        XCTAssertTrue(
            session(app, ScriptedAthlete.sessionToday).waitForExistence(timeout: UITestTimeout.step),
            "Undo did not bring the session back: \(app.debugDescription)")
        XCTAssertEqual(
            athlete.ownPlan.sessions.first { $0.recorded == ScriptedAthlete.sessionToday }?.dayOffset, 0,
            "The server still holds the session on another day.")
    }

    /// Today's session opens from Today as it does from the plan: moved to tomorrow it leaves the day,
    /// which says so, and Undo brings it back.
    @MainActor
    func testASessionOpensFromTodayAndComesBack() throws {
        let athlete = try serveAthlete()
        athlete.setPlan(.zoned(Self.accountZone))
        let app = launchApp(.athlete)
        let row = todaysHeadline(app)
        XCTAssertTrue(
            row.waitUntilHittable(timeout: UITestTimeout.launch),
            "Today's session is not a button: \(app.debugDescription)")
        auditScreen("Today, its session a button", in: app)
        row.tap()
        waitForChanges(app)

        let today = ZonedWeek(zone: Self.accountZone, dayOffset: 0).today
        pick(today.adding(1), after: today, in: app)
        let move = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Move to '")).firstMatch
        XCTAssertTrue(move.waitUntilHittable(), "Another day offers no move: \(app.debugDescription)")
        move.tap()

        let moved = app.element(containing: "\(ScriptedAthlete.sessionToday) moved to ")
        XCTAssertTrue(
            moved.waitForExistence(timeout: UITestTimeout.step), "Today does not say the move: \(app.debugDescription)")
        XCTAssertTrue(row.waitForNonExistence(timeout: UITestTimeout.step), "Today kept the moved session.")
        app.buttons["Undo"].tap()
        XCTAssertTrue(
            row.waitUntilHittable(), "Undo did not bring the session back to Today: \(app.debugDescription)")
        XCTAssertTrue(moved.waitForNonExistence(timeout: UITestTimeout.step), "Undo left the move said.")
    }

    /// A new title saves and is drawn; made a rest day, the session leaves the week.
    @MainActor
    func testASessionIsRewrittenThenRested() throws {
        let (app, athlete) = try openWeek()
        openToday(app)
        let title = app.textFields["Title"]
        app.scroll(app.topList, to: title)
        title.tap()
        title.typeText(" with Sam")
        let save = app.buttons["Save"]
        app.scroll(app.topList, to: save, band: 0.15...0.4)
        save.tap()

        let rewritten = athlete.ownPlan
        waitUntil("The title did not reach the server.") {
            rewritten.sessions.contains { $0.title.contains("with Sam") }
        }
        let renamed = app.buttons.matching(
            NSPredicate(format: "label CONTAINS 'with Sam'")
        ).firstMatch
        XCTAssertTrue(
            renamed.waitForExistence(timeout: UITestTimeout.step),
            "The week does not show the title: \(app.debugDescription)")
        renamed.tap()
        let rest = app.buttons["Rest day"]
        app.scroll(app.topList, to: rest)
        rest.tap()
        XCTAssertTrue(
            renamed.waitForNonExistence(timeout: UITestTimeout.step), "A rest day still opens as a session.")
        XCTAssertTrue(rewritten.sessions.contains { $0.isRest }, "The rest day did not reach the server.")
        // Rested after it was rewritten, a restore would take back both edits.
        XCTAssertFalse(app.buttons["Undo"].exists, "Undo is offered where it would lose the first edit.")
    }

    /// At the largest text size the session's steps and every change stay reachable.
    @MainActor
    func testTheSessionHoldsAtTheLargestTextSize() throws {
        let (app, _) = try openWeek(arguments: Self.largestText)
        openToday(app)
        auditScreen("A planned session, largest text", in: app)
        let rest = app.buttons["Rest day"]
        app.scroll(app.topList, to: rest)
        XCTAssertTrue(rest.waitUntilHittable(), "Rest cannot be reached: \(app.debugDescription)")
        auditScreen("A planned session's changes, largest text", in: app)
    }

    /// At the largest text size the session's button on Today is reached and opens it, and so does its
    /// row in the day's timeline.
    @MainActor
    func testTodaysSessionOpensAtTheLargestTextSize() throws {
        let athlete = try serveAthlete()
        athlete.setPlan(.zoned(Self.accountZone))
        let app = launchApp(.athlete, arguments: Self.largestText)
        let row = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Coming up: \(ScriptedAthlete.sessionToday)")
        ).firstMatch
        XCTAssertTrue(
            row.waitUntilHittable(timeout: UITestTimeout.launch),
            "The timeline's session is not a button: \(app.debugDescription)")
        XCTAssertFalse(app.buttons[ScriptedAthlete.sessionToday].exists, "The timeline's row is in the tree twice.")
        row.tap()
        waitForChanges(app)
        app.closeSheet(timeout: UITestTimeout.step)

        let headline = todaysHeadline(app)
        app.scroll(app.scrollViews.firstMatch, to: headline)
        XCTAssertTrue(headline.waitUntilHittable(), "The session cannot be reached: \(app.debugDescription)")
        auditScreen("Today's session, largest text", in: app)
        headline.tap()
        waitForChanges(app)
    }

    // MARK: - Steps

    /// The session's headline on Today: the button whose label is its title, then its facts.
    @MainActor
    private func todaysHeadline(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(ScriptedAthlete.sessionToday), "))
            .firstMatch
    }

    @MainActor
    private func openWeek(arguments: [String] = []) throws -> (XCUIApplication, ScriptedAthlete) {
        let athlete = try serveAthlete()
        athlete.setPlan(.zoned(Self.accountZone))
        let app = launchApp(.athlete, arguments: arguments)
        app.openTab("Plan")
        return (app, athlete)
    }

    /// The button of the session titled `title`, whose label says its date first.
    @MainActor
    private func session(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", \(title)")).firstMatch
    }

    /// Opens today's session.
    @MainActor
    private func openToday(_ app: XCUIApplication) {
        let row = session(app, ScriptedAthlete.sessionToday)
        app.scroll(app.scrollViews.firstMatch, to: row)
        XCTAssertTrue(row.waitUntilHittable(), "Today's session does not open: \(app.debugDescription)")
        row.tap()
        waitForChanges(app)
    }

    /// Waits for the session's sheet, with the changes it offers.
    @MainActor
    private func waitForChanges(_ app: XCUIApplication) {
        XCTAssertTrue(
            app.staticTexts["Edit session"].waitForExistence(timeout: UITestTimeout.step)
                || app.buttons["Rest day"].exists,
            "The session offers no change: \(app.debugDescription)")
    }

    /// Picks `day` in the system's calendar, a month on when it is in the next one.
    @MainActor
    private func pick(_ day: Day, after today: Day, in app: XCUIApplication) {
        let picker = app.datePickers.firstMatch
        app.scroll(app.topList, to: picker)
        picker.tap()
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        style.timeZone = .gmt
        style.locale = Locale(identifier: "en_US")
        let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", day.date.formatted(style)))
            .firstMatch
        if !choice.waitForExistence(timeout: UITestTimeout.step) {
            app.buttons["Next Month"].tap()
        }
        XCTAssertTrue(choice.waitUntilHittable(), "The calendar does not offer \(day.text): \(app.debugDescription)")
        choice.tap()
        waitFor(choice, NSPredicate(format: "selected == true"), in: app, "The calendar did not pick \(day.text).")
        // The calendar is a popover: a tap beside it closes it, made under it because the top of the
        // screen can be the Dynamic Island, which takes the tap.
        let calendar = app.buttons["PopoverDismissRegion"]
        calendar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(
            calendar.waitForNonExistence(timeout: UITestTimeout.step),
            "The calendar stayed open: \(app.debugDescription)")
    }
}
