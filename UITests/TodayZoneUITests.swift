// ABOUTME: End-to-end tests of Today in the account's own time zone, a day ahead of the device's, and of its day turning.
// ABOUTME: A plan body the server broke reading as a failure is DravrPlan's PlanDecodingTests and PlanStoreTests.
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

    /// With the device a day ahead of the account, Today and the plan read the account's today, not the
    /// device's. When the server's today turns (the account's midnight passed), the app's return to
    /// the foreground reads the new day on both, even when that day opens another week.
    @MainActor
    func testTodayFollowsTheAccountZoneAndTurnsWithItsDay() throws {
        let athlete = try serveAthlete()
        athlete.setPlan(.zoned(Self.accountZone))
        let app = launchApp(.athlete, environment: ["TZ": Self.deviceZone])

        let today = ZonedWeek(zone: Self.accountZone, dayOffset: 0).today
        waitForToday(in: app, listing: ScriptedAthlete.sessionToday, "the account's today")
        auditScreen("Today", in: app)
        XCTAssertFalse(
            app.element(containing: ScriptedAthlete.sessionTomorrow).exists,
            "Today reads the device's today, a day ahead of the account's: \(app.debugDescription)")
        assertPlanMarksToday(app, on: today, session: ScriptedAthlete.sessionToday)

        app.openTab("Today")
        athlete.turnTheDay()
        app.leaveAndReturn()
        waitForToday(in: app, listing: ScriptedAthlete.sessionTomorrow, "the account's new day")
        assertPlanMarksToday(app, on: today.adding(1), session: ScriptedAthlete.sessionTomorrow)
        let mondays = athlete.queries(of: "/api/me/calendar").compactMap { $0["from"] }
        XCTAssertTrue(
            mondays.contains(ZonedWeek(zone: Self.accountZone, dayOffset: 1).monday(of: today.adding(1)).text),
            "The week holding the account's new day was never read: \(mondays)")
    }

    // MARK: - Steps

    /// Waits until Today lists `session` as the day's session to come.
    @MainActor
    private func waitForToday(in app: XCUIApplication, listing session: String, _ day: String) {
        XCTAssertTrue(
            app.element(containing: "Coming up: \(session)").waitForExistence(timeout: UITestTimeout.launch),
            "Today does not list \(day)'s session (\(session)): \(app.debugDescription)")
    }

    /// Shows the plan and checks that the row marked Today is `day`, with
    /// `session` on it.
    @MainActor
    private func assertPlanMarksToday(_ app: XCUIApplication, on day: Day, session: String) {
        app.openTab("Plan")
        let heading = Self.rowDate(day)
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "\(heading), Today")
        ).firstMatch
        XCTAssertTrue(
            row.waitForExistence(timeout: UITestTimeout.step),
            "The week does not mark \(heading) as today: \(app.debugDescription)")
        waitFor(
            row, NSPredicate(format: "label CONTAINS %@", session), in: app,
            "Today's row of the week does not list \(session).")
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
}
