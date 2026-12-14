// ABOUTME: End-to-end tests of Today: sign in against the scripted server, read the strip, open the sheet, switch to the week.
// ABOUTME: Covers a week with a plan, an athlete with none, a flick on the sheet, and home opening the personal thread.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class TodayUITests: XCTestCase {
    /// Seconds allowed for a cold launch and a sign-in on a loaded CI simulator.
    private static let launchTimeout: TimeInterval = 60
    /// Seconds allowed for the sheet to open, switch or settle after a gesture.
    private static let settleTimeout: TimeInterval = 10

    /// Signs the scripted athlete in and returns the app on its home, with the server running.
    @MainActor
    private func signIn(plan: ScriptedAccount.Plan) throws -> (XCUIApplication, ScriptedAccount) {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let account = ScriptedAccount(plan: plan, issuer: address.baseURL)
        let server = try ScriptedServer.start(
            port: address.port, timeout: Self.settleTimeout, router: account.answer)
        addTeardownBlock { server.stop() }

        let app = XCUIApplication.english()
        app.launch()
        addTeardownBlock { @MainActor in
            // A sheet left open covers the avatar; the system's close or confirm button dismisses it.
            app.closeSheet(timeout: Self.settleTimeout)
            app.signOut(timeout: Self.settleTimeout)
        }
        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: Self.launchTimeout), "The app never offered to sign in.")
        signIn.tap()
        return (app, account)
    }

    /// Opens the sheet from the strip whose sentence is `stripLabel`.
    @MainActor
    private func openToday(_ app: XCUIApplication, strip stripLabel: String) {
        let strip = app.buttons[stripLabel]
        XCTAssertTrue(
            strip.waitForExistence(timeout: Self.launchTimeout),
            "The Today strip never read \"\(stripLabel)\"; the shell shows: \(app.debugDescription)")
        strip.tap()
    }

    /// Switches the open sheet to the week.
    @MainActor
    private func showWeek(_ app: XCUIApplication) {
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: Self.settleTimeout), "The sheet has no Week option.")
        week.tap()
    }

    /// A week with a plan: the strip names today's session with its length; the sheet lists the day
    /// as the server orders it, with its structure chart and where the session lives, then the
    /// session's steps and the sync state; the week reads
    /// each day in full, today raised, rest as rest, and the day before the history as unknown,
    /// and marks no day done, as the strip does not.
    @MainActor
    func testPlannedWeekReadsOnTheStripTheSheetAndTheWeek() throws {
        let (app, account) = try signIn(plan: .week)

        openToday(app, strip: "Today: Threshold run · 1h 1m · on Garmin Connect. Open Today.")
        let upcoming = app.element("Coming up: Threshold run · 1h 1m")
        XCTAssertTrue(
            upcoming.waitForExistence(timeout: Self.settleTimeout), "Today's session is not in the day's timeline.")
        auditScreen("Today sheet, Day pane", in: app)
        let ride = app.element("Done: Morning ride · 1h")
        XCTAssertTrue(ride.exists, "Today's ride is not in the day's timeline.")
        XCTAssertTrue(app.staticTexts["Threshold run"].exists, "The session's heading is missing.")
        XCTAssertTrue(app.element("3 × Interval, Recovery · 4m · Z1").exists, "The session's set is missing.")

        // The timeline keeps the server's order: the check-in, the coach's publish, the session, the ride.
        let checkIn = app.element("Check-in")
        let published = app.element("Marc updated your plan")
        XCTAssertTrue(checkIn.exists && published.exists, "The check-in or the coach's publish is missing.")
        XCTAssertLessThan(checkIn.frame.minY, published.frame.minY, "The check-in comes after the publish.")
        XCTAssertLessThan(published.frame.minY, upcoming.frame.minY, "The publish comes after the session.")
        XCTAssertLessThan(upcoming.frame.minY, ride.frame.minY, "The session comes after the ride.")

        XCTAssertTrue(
            app.element(
                "Structure: Warm-up · 15m · Z2, 3 × Interval · 8m · Threshold, Recovery · 4m · Z1, and Cool-down · 10m · Z1"
            ).exists, "The session's structure chart is missing or misspoken.")
        XCTAssertTrue(
            app.element(containing: "On Garmin Connect since").exists, "Where the session lives is not shown.")
        XCTAssertTrue(app.element(containing: "Last synced").exists, "The sheet says nothing about the sync.")
        XCTAssertTrue(account.requests.contains("GET /api/me/today"), "Today was never read from the server.")

        app.swipeUp()
        XCTAssertTrue(
            upcoming.waitUntilHittable(timeout: Self.settleTimeout),
            "The sheet's body stayed scrolled off screen after a flick on short content.")

        showWeek(app)
        let sunday = app.element("Sunday, November 29, Today, Threshold run, 1h 1m, Morning ride · 1h")
        XCTAssertTrue(sunday.waitForExistence(timeout: Self.settleTimeout), "Today's row of the week is missing.")
        auditScreen("Today sheet, Week pane", in: app)
        XCTAssertTrue(app.element("Tuesday, November 24, Steady run, 50m").exists, "A session day is misread.")
        XCTAssertTrue(app.element("Saturday, November 28, Rest").exists, "The rest day is misread.")
        XCTAssertTrue(
            app.element("Monday, November 23, Nothing planned, This day is older than your stored activities.")
                .exists, "The day before the history reads like a day with nothing recorded.")

        app.swipeUp()
        XCTAssertTrue(
            sunday.waitUntilHittable(timeout: Self.settleTimeout),
            "The week stayed scrolled off screen after a flick on short content.")
        XCTAssertTrue(account.requests.contains("GET /api/me/calendar"), "The plan was never read from the server.")
    }

    /// No plan: the strip and the sheet say so once, in muted text rather than as a session's
    /// heading, and the week lists only what was recorded under its one "no plan yet" line.
    @MainActor
    func testNoPlanSaysSoOnceAndListsOnlyWhatWasRecorded() throws {
        let (app, _) = try signIn(plan: .none)

        openToday(app, strip: "Today: No plan yet. Open Today.")
        XCTAssertTrue(
            app.element("Done: Morning ride · 1h").waitForExistence(timeout: Self.settleTimeout),
            "Today's ride is not in the day's timeline.")
        auditScreen("Today sheet, Day pane with no plan", in: app)
        XCTAssertTrue(app.element("No plan yet").exists, "The sheet does not say there is no plan.")
        XCTAssertFalse(
            app.element(containing: "Structure:").exists, "A day with no plan draws a session's structure.")
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Coming up'")).firstMatch.exists,
            "A day with no plan lists a session to come.")

        showWeek(app)
        let wednesday = app.element("Wednesday, November 25")
        XCTAssertTrue(
            wednesday.waitForExistence(timeout: Self.settleTimeout),
            "A day with nothing recorded reads more than its date.")
        auditScreen("Today sheet, Week pane with no plan", in: app)
        XCTAssertTrue(
            app.element("Sunday, November 29, Today, Morning ride · 1h").exists,
            "Today's row reads more than its date and its ride: with no plan, nothing was planned to be done.")
        XCTAssertFalse(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Nothing planned'"))
                .firstMatch.exists, "The week repeats on every day what its one line already says.")
    }

    /// An athlete with no thread at all lands in the personal thread the app opens for them, not
    /// on an empty home.
    @MainActor
    func testNoThreadOpensThePersonalThread() throws {
        let (app, account) = try signIn(plan: .none)

        XCTAssertTrue(
            app.element("Message to Dravr").waitForExistence(timeout: Self.launchTimeout),
            "Home did not open on the personal thread; the shell shows: \(app.debugDescription)")
        auditScreen("Personal thread, first opened", in: app)
        XCTAssertFalse(app.staticTexts["No threads yet."].exists, "Home still shows an empty list.")
        XCTAssertTrue(
            account.requests.contains("POST /api/chat/personal/topics"), "The app never opened a topic.")
    }
}
