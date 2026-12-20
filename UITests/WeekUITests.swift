// ABOUTME: End-to-end tests of the Week view's pages: a week at a time within the plan, and back to this week.
// ABOUTME: And a plan card's line about the plan's later weeks, which opens the Week view on the first of them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class WeekUITests: XCTestCase {
    /// The account's zone: UTC, so the account's civil days are the real date's.
    private static let accountZone = TimeZone.gmt
    /// The calendar route, whose `from` names the week each read asked for.
    private static let calendarPath = "/api/me/calendar"

    private var server: ScriptedServer?

    override func tearDown() {
        server?.stop()
        server = nil
        super.tearDown()
    }

    /// The scripted plan holds this week and says nothing past next week: the view pages forward
    /// once, then stops; "This week" brings it back; it pages back into the history; and a switch
    /// to Today and back keeps the week the athlete paged to.
    @MainActor
    func testTheWeekPagesWithinThePlanAndComesBack() throws {
        let (app, athlete) = try launchAthlete(plan: .zoned(Self.accountZone))
        let week = ZonedWeek(zone: Self.accountZone, dayOffset: 0)
        let thisMonday = week.monday(of: week.today)
        openWeek(app)

        XCTAssertTrue(
            heading(app, "This week · ").waitForExistence(timeout: UITestTimeout.step),
            "The Week view does not open on this week: \(app.debugDescription)")
        XCTAssertFalse(app.buttons["This week"].exists, "This week offers a way back to itself.")
        let following = app.buttons["Following week"]
        XCTAssertTrue(following.isEnabled, "A plan with next week written cannot page to it.")
        following.tap()
        XCTAssertTrue(
            heading(app, "Next week · ").waitForExistence(timeout: UITestTimeout.step),
            "Following week does not show next week.")
        waitForRead(of: thisMonday.adding(7), by: athlete)
        XCTAssertFalse(following.isEnabled, "The view pages past the plan's last week.")
        auditScreen("Today sheet, Week pane on next week", in: app)

        app.buttons["This week"].tap()
        XCTAssertTrue(
            heading(app, "This week · ").waitForExistence(timeout: UITestTimeout.step),
            "This week does not bring the view back.")
        XCTAssertTrue(
            app.buttons["This week"].waitForNonExistence(timeout: UITestTimeout.step),
            "The way back stays on the week it leads to.")

        let previous = app.buttons["Previous week"]
        XCTAssertTrue(previous.isEnabled, "The view cannot page back into the history.")
        previous.tap()
        XCTAssertTrue(
            heading(app, "Last week · ").waitForExistence(timeout: UITestTimeout.step),
            "Previous week does not show last week.")
        waitForRead(of: thisMonday.adding(-7), by: athlete)
        auditScreen("Today sheet, Week pane on last week", in: app)

        app.buttons["Today"].firstMatch.tap()
        app.buttons["Week"].firstMatch.tap()
        XCTAssertTrue(
            heading(app, "Last week · ").waitForExistence(timeout: UITestTimeout.step),
            "A switch to Today and back lost the week the athlete paged to.")
    }

    /// In the athlete's own thread, a plan card's line about the weeks it holds back is a button
    /// that opens the Week view on the first of them: the week after the card's last.
    @MainActor
    func testAPlanCardsLaterWeeksOpenTheWeekView() throws {
        let stored = try capturedSceneRow()
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(
            rows: [
                ScriptedPierre.Row(
                    id: "plan-q", role: "user", content: "Show me my plan.", createdAt: .now.addingTimeInterval(-120)),
                ScriptedPierre.Row(
                    id: "plan-a", role: "assistant", content: stored.content, createdAt: .now.addingTimeInterval(-60),
                    sceneBlocks: stored.sceneBlocks),
            ], turns: [], issuer: address.baseURL)
        server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        let app = launchApp(.athlete)

        // The captured card shows the weeks of 2026-11-23 and 2026-11-30 and holds four back.
        let more = app.buttons["4 more weeks in the plan"]
        XCTAssertTrue(
            more.waitForExistence(timeout: UITestTimeout.launch),
            "The card's later weeks are not a button: \(app.debugDescription)")
        app.scroll(app.scrollViews.firstMatch, to: more, whenAbsent: .towardsStart)
        more.tap()

        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Dec 7")).firstMatch
                .waitForExistence(timeout: UITestTimeout.step),
            "The line does not open the week of December 7: \(app.debugDescription)")
        XCTAssertTrue(app.buttons["Week"].firstMatch.isSelected, "The sheet does not open on its Week view.")
        auditScreen("Week pane opened from a plan card", in: app)
    }

    // MARK: - Steps

    /// Signs the scripted athlete in with `plan`, the app launched with `arguments`.
    @MainActor
    private func launchAthlete(
        plan: ScriptedAthlete.PlanAnswer, arguments: [String] = []
    ) throws -> (XCUIApplication, ScriptedAthlete) {
        let athlete = try serveAthlete()
        athlete.setPlan(plan)
        let app = launchApp(.athlete, arguments: arguments)
        return (app, athlete)
    }

    /// Opens the Today sheet from the strip and switches it to the week.
    @MainActor
    private func openWeek(_ app: XCUIApplication) {
        let strip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
        XCTAssertTrue(
            strip.waitForExistence(timeout: UITestTimeout.launch),
            "The Today strip never appeared: \(app.debugDescription)")
        strip.tap()
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: UITestTimeout.step), "The Today sheet has no Week view.")
        week.tap()
    }

    /// The week's heading, which begins with `prefix`.
    @MainActor
    private func heading(_ app: XCUIApplication, _ prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Waits until the calendar was read for the week starting on `monday`.
    private func waitForRead(of monday: Day, by athlete: ScriptedAthlete) {
        let read = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                athlete.queries(of: Self.calendarPath).contains { $0["from"] == monday.text }
            }, object: nil)
        XCTAssertEqual(
            XCTWaiter.wait(for: [read], timeout: UITestTimeout.step), .completed,
            "The week of \(monday.text) was never read.")
    }

    /// The captured history row of a reply with a chart, a table and the plan card.
    private func capturedSceneRow() throws -> (content: String, sceneBlocks: String) {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "scene-blocks.message", withExtension: "json"),
            "The captured scene row is not in the test bundle.")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return (try XCTUnwrap(object["content"] as? String), try XCTUnwrap(object["scene_blocks"] as? String))
    }
}
