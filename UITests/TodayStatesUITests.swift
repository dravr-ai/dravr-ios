// ABOUTME: End-to-end tests of what Today says about the day the server shows: a rest day, and the check-in opened from Today.
// ABOUTME: Tomorrow in the evening, a failed sync and a revalidated day are DravrPlan's TodayWordsTests and TodayStoreTests.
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
        let app = launchApp(.athlete)
        return (app, athlete)
    }

    @MainActor
    private func strip(_ app: XCUIApplication, beginningWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// A day the plan keeps free reads as rest, once, as the day's headline over the line that says
    /// the plan keeps it free, and draws no session.
    @MainActor
    func testARestDayReadsAsRest() throws {
        let (app, _) = try launch(plan: .rest(Self.accountZone))

        let rest = strip(app, beginningWith: "Today: Rest. Open Today.")
        XCTAssertTrue(rest.waitForExistence(timeout: UITestTimeout.launch), "The strip does not say rest.")
        rest.tap()
        let detail = app.staticTexts["A planned day off training."]
        XCTAssertTrue(
            detail.waitForExistence(timeout: UITestTimeout.step),
            "The rest day says nothing under its headline: \(app.debugDescription)")
        // The strip under the sheet says "Rest" too: the headline is the one right above its line.
        let headline = try XCTUnwrap(
            app.staticTexts.matching(NSPredicate(format: "label == 'Rest'")).allElementsBoundByIndex
                .filter { $0.frame.maxY <= detail.frame.minY + 1 }.max { $0.frame.maxY < $1.frame.maxY },
            "The sheet does not head the day as rest: \(app.debugDescription)")
        XCTAssertGreaterThan(
            headline.frame.height, detail.frame.height, "Rest is set like a footnote, not as the day's headline.")
        auditScreen("Today sheet, rest day", in: app)
        XCTAssertFalse(app.element(containing: "Structure:").exists, "A rest day draws a session's structure.")
        XCTAssertFalse(app.element(containing: "Coming up").exists, "A rest day lists a session to come.")
    }

    /// A check-in the day asks and the athlete has not answered marks the strip, which still opens
    /// Today. Its row there opens the check-in in Today's place; once sent, the strip's mark goes and
    /// the row says the check-in was answered, and when, and opens the answer while it can change.
    @MainActor
    func testAWaitingCheckInOpensFromTodayAndSaysWhenItWasAnswered() throws {
        let (app, athlete) = try launch(plan: .zoned(Self.accountZone))
        let strip = strip(app, beginningWith: "Today: \(ScriptedAthlete.sessionToday)")
        XCTAssertTrue(strip.waitForExistence(timeout: UITestTimeout.launch), "The strip never appeared.")
        waitFor(
            strip, NSPredicate(format: "value == %@", "Check-in to answer"), in: app,
            "The strip does not say the check-in waits.")
        auditScreen("Home, strip with a check-in to answer", in: app)

        strip.tap()
        let answer = app.buttons["Answer today's check-in"]
        XCTAssertTrue(
            answer.waitUntilHittable(timeout: UITestTimeout.step),
            "Today offers no check-in to answer: \(app.debugDescription)")
        auditScreen("Today sheet, check-in to answer", in: app)
        answer.tap()
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The row did not open the check-in: \(app.debugDescription)")
        XCTAssertTrue(
            app.buttons["Week"].firstMatch.waitForNonExistence(timeout: UITestTimeout.step),
            "Today stayed open under the check-in.")
        app.buttons["None"].tap()
        let send = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Send to '")).firstMatch
        waitFor(send, NSPredicate(format: "enabled == true"), in: app, "The answer cannot be sent.")
        send.tap()
        waitUntil("The answer never reached the server.") { athlete.checkIn.answers.count == 1 }
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForNonExistence(timeout: UITestTimeout.step),
            "The check-in stayed open once sent.")

        waitFor(
            strip, NSPredicate(format: "NOT (value CONTAINS %@)", "Check-in"), in: app,
            "The strip still says the check-in waits once it was answered.")
        strip.tap()
        let answered = app.buttons["Check-in answered"]
        XCTAssertTrue(
            answered.waitForExistence(timeout: UITestTimeout.step),
            "Today does not say the check-in was answered: \(app.debugDescription)")
        XCTAssertFalse((answered.value as? String ?? "").isEmpty, "The answered row does not say when.")
        XCTAssertFalse(app.buttons["Answer today's check-in"].exists, "Today still asks for the answer given.")
        auditScreen("Today sheet, check-in answered", in: app)
        answered.tap()
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "An answer that can still change does not open from its row.")
    }

    // MARK: - Steps

    /// The weekday of `day` as the app words it in English.
    private static func weekday(of day: Day) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: Locale(identifier: "en_US"))
        style.timeZone = TimeZone.gmt
        return day.date.formatted(style.weekday(.wide))
    }

}
