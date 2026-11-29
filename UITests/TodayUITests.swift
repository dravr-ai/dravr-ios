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
    /// Pins the interface language and region so the labels below match the English catalog values.
    private static let englishLaunchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    /// Signs the scripted athlete in and returns the app on its home, with the server running.
    @MainActor
    private func signIn(plan: ScriptedAccount.Plan) throws -> (XCUIApplication, ScriptedAccount) {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let account = ScriptedAccount(plan: plan, issuer: address.baseURL)
        let server = try ScriptedServer.start(
            port: address.port, timeout: Self.settleTimeout, router: account.answer)
        addTeardownBlock { server.stop() }

        let app = XCUIApplication()
        app.launchArguments += Self.englishLaunchArguments
        app.launch()
        addTeardownBlock { @MainActor in
            // A sheet left open covers the avatar; the system's close or confirm button dismisses it.
            for name in ["Done", "Close"] where app.buttons[name].firstMatch.exists {
                app.buttons[name].firstMatch.tap()
            }
            app.signOut(timeout: Self.settleTimeout)
        }
        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: Self.launchTimeout), "The app never offered to sign in.")
        signIn.tap()
        return (app, account)
    }

    /// The element VoiceOver reads as `label`, whatever kind of element draws it.
    @MainActor
    private func element(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Waits until `element` can be tapped where it is drawn: on screen and not covered.
    @MainActor
    private func waitUntilHittable(_ element: XCUIElement, _ message: String) {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: Self.settleTimeout), .completed, message)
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

    /// A week with a plan: the strip names today's session with its length; the sheet lists the
    /// ride recorded today and the session still to come, then the session's steps; the week reads
    /// each day in full, today raised, rest as rest, and the day before the history as unknown,
    /// and marks no day done, as the strip does not.
    @MainActor
    func testPlannedWeekReadsOnTheStripTheSheetAndTheWeek() throws {
        let (app, account) = try signIn(plan: .week)

        openToday(app, strip: "Today: Threshold run · 1h 1m. Open Today.")
        let upcoming = element(app, "Coming up: Threshold run · 1h 1m")
        XCTAssertTrue(
            upcoming.waitForExistence(timeout: Self.settleTimeout), "Today's session is not in the day's timeline.")
        XCTAssertTrue(element(app, "Done: Morning ride · 1h").exists, "Today's ride is not in the day's timeline.")
        XCTAssertTrue(app.staticTexts["Threshold run"].exists, "The session's heading is missing.")
        XCTAssertTrue(element(app, "3 × Interval, Recovery · 4m · Z1").exists, "The session's set is missing.")

        app.swipeUp()
        waitUntilHittable(upcoming, "The sheet's body stayed scrolled off screen after a flick on short content.")

        showWeek(app)
        let sunday = element(app, "Sunday, November 29, Today, Threshold run, 1h 1m, Morning ride · 1h")
        XCTAssertTrue(sunday.waitForExistence(timeout: Self.settleTimeout), "Today's row of the week is missing.")
        XCTAssertTrue(element(app, "Tuesday, November 24, Steady run, 50m").exists, "A session day is misread.")
        XCTAssertTrue(element(app, "Saturday, November 28, Rest").exists, "The rest day is misread.")
        XCTAssertTrue(
            element(app, "Monday, November 23, Nothing planned, This day is older than your stored activities.")
                .exists, "The day before the history reads like a day with nothing recorded.")

        app.swipeUp()
        waitUntilHittable(sunday, "The week stayed scrolled off screen after a flick on short content.")
        XCTAssertTrue(account.requests.contains("GET /api/me/calendar"), "The plan was never read from the server.")
    }

    /// No plan: the strip and the sheet say so once, in muted text rather than as a session's
    /// heading, and the week lists only what was recorded under its one "no plan yet" line.
    @MainActor
    func testNoPlanSaysSoOnceAndListsOnlyWhatWasRecorded() throws {
        let (app, _) = try signIn(plan: .none)

        openToday(app, strip: "Today: No plan yet. Open Today.")
        XCTAssertTrue(
            element(app, "Done: Morning ride · 1h").waitForExistence(timeout: Self.settleTimeout),
            "Today's ride is not in the day's timeline.")
        XCTAssertTrue(element(app, "No plan yet").exists, "The sheet does not say there is no plan.")
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Coming up'")).firstMatch.exists,
            "A day with no plan lists a session to come.")

        showWeek(app)
        let wednesday = element(app, "Wednesday, November 25")
        XCTAssertTrue(
            wednesday.waitForExistence(timeout: Self.settleTimeout),
            "A day with nothing recorded reads more than its date.")
        XCTAssertTrue(
            element(app, "Sunday, November 29, Today, Morning ride · 1h").exists,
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
            element(app, "Message to Dravr").waitForExistence(timeout: Self.launchTimeout),
            "Home did not open on the personal thread; the shell shows: \(app.debugDescription)")
        XCTAssertFalse(app.staticTexts["No threads yet."].exists, "Home still shows an empty list.")
        XCTAssertTrue(
            account.requests.contains("POST /api/chat/personal/topics"), "The app never opened a topic.")
    }
}
