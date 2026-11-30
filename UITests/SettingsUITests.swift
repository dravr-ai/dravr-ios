// ABOUTME: End-to-end tests of Settings: the rows the server backs, data sources and their connect sheets, the coach relationship.
// ABOUTME: Also account deletion end to end: a refused password, then the deletion and the signed-out receipt.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class SettingsUITests: XCTestCase {
    /// Settings shows the account, the coach the server names from `/api/groups/mine`, the
    /// language hint and nothing the server does not back. The coach's screen reads who sees what
    /// and the coach's permissions as switches the athlete cannot flip here, and the read log.
    /// Data sources lists the connected source apart from the others; a source whose card says a
    /// consent is required opens its terms first and holds Continue until they are accepted, and
    /// Intervals.icu opens its sheet.
    @MainActor
    func testSettingsReadsTheAccountItsCoachAndItsDataSources() throws {
        let athlete = try serveAthlete()
        let app = openSettings(athlete)
        defer {
            closeSheet(app)
            app.signOut(timeout: UITestTimeout.step)
        }

        XCTAssertTrue(app.element(containing: ScriptedAthlete.displayName).exists, "The profile row is missing.")
        XCTAssertTrue(
            app.element(containing: "Signed in as \(ScriptedAthlete.email)").exists, "The signed-in email is missing.")
        for invented in ["Apple Health", "Export Data", "Push Notifications", "Email Updates"] {
            XCTAssertFalse(
                app.element(containing: invented).exists, "Settings shows \"\(invented)\", which nothing backs.")
        }

        let coach = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "\(ScriptedAthlete.coachName) · your coach")
        ).firstMatch
        XCTAssertTrue(
            coach.waitForExistence(timeout: UITestTimeout.step),
            "The coach named by the member's groups is not listed: \(app.debugDescription)")
        XCTAssertTrue(coach.label.contains(ScriptedAthlete.coachedGroupName), "The coach's group is not named.")
        let hint = app.element("Dravr follows your iPhone's language. Your agent replies in it too.")
        scrollTo(hint, in: app)
        XCTAssertTrue(hint.exists, "The language hint is missing.")

        coach.tap()
        readCoachRelationship(app, athlete)
        readDataSources(app, athlete)
    }

    /// Deleting the account asks for the email and the password; a password the server refuses
    /// is said under the form, and the deletion that goes through ends on the signed-out screen
    /// with the receipt the server issued.
    @MainActor
    func testAccountDeletionEndsSignedOutWithTheReceipt() throws {
        let athlete = try serveAthlete()
        let app = openSettings(athlete)

        let delete = app.buttons.matching(NSPredicate(format: "label == 'Delete account'")).firstMatch
        scrollTo(delete, in: app)
        delete.tap()
        let email = app.textFields.matching(
            NSPredicate(format: "placeholderValue == %@", "Type \(ScriptedAthlete.email)")
        ).firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: UITestTimeout.step), "The deletion form never opened.")
        XCTAssertTrue(
            app.element("These providers will be disconnected: Strava").exists,
            "The providers to disconnect are not named.")
        let submit = app.buttons.matching(NSPredicate(format: "label == 'Delete account'")).allElementsBoundByIndex.last
        XCTAssertFalse(submit?.isEnabled ?? true, "Deletion is offered before the email is typed.")

        email.tap()
        email.typeText(ScriptedAthlete.email)
        let password = app.secureTextFields.matching(NSPredicate(format: "placeholderValue == 'Password'")).firstMatch
        password.tap()
        password.typeText("not-the-password")
        confirmDeletion(app)
        XCTAssertTrue(
            app.element(containing: "That password is incorrect.").waitForExistence(timeout: UITestTimeout.step),
            "A refused password is not said: \(app.debugDescription)")

        password.tap()
        password.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + ScriptedAthlete.password)
        confirmDeletion(app)
        XCTAssertTrue(
            app.element("Your account is deleted").waitForExistence(timeout: UITestTimeout.step),
            "The deletion did not end on the signed-out screen: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(containing: "Deletion receipt fb572f1a-4e3b-4f2e-aa07-e5be1769da69").exists,
            "The server's receipt is not shown.")
        XCTAssertTrue(app.buttons["Sign in"].exists, "The deleted account's screen offers no way to sign in.")
        let attempts = athlete.bodies(of: "POST", "/api/user/account-deletion")
        XCTAssertEqual(attempts.count, 2, "The deletion was not asked for exactly twice.")
        XCTAssertTrue(
            attempts.allSatisfy { $0.contains(ScriptedAthlete.email) },
            "A deletion request did not carry the typed email.")
    }

    // MARK: - Steps

    /// The coach's screen: who sees what, the coach's permissions held still, and the read log.
    @MainActor
    private func readCoachRelationship(_ app: XCUIApplication, _ athlete: ScriptedAthlete) {
        XCTAssertTrue(
            app.element("\(ScriptedAthlete.coachName) sees your training, your plan and your messages here.")
                .waitForExistence(timeout: UITestTimeout.step),
            "The coach's screen does not say what the coach sees: \(app.debugDescription)")
        let permissions = app.switches
        XCTAssertTrue(
            app.element("What your human coach can do").exists, "The coach's permissions have no heading.")
        XCTAssertGreaterThan(permissions.count, 0, "The coach's permissions are not listed.")
        for index in 0..<permissions.count {
            XCTAssertFalse(
                permissions.element(boundBy: index).isEnabled,
                "A permission can be flipped from Settings: \(permissions.element(boundBy: index).label)")
        }
        XCTAssertTrue(
            permissions.allElementsBoundByIndex.contains { $0.value as? String == "1" }
                && permissions.allElementsBoundByIndex.contains { $0.value as? String == "0" },
            "The permissions do not show the server's mix of granted and not granted.")
        let readLog = app.element("What your coach read")
        scrollTo(readLog, in: app)
        XCTAssertTrue(readLog.exists, "The read log is missing.")
        XCTAssertTrue(
            athlete.count("GET /api/groups/\(ScriptedAthlete.coachedGroupID)/members/me/coach-reads") >= 1,
            "The read log was never read from the server.")
        app.navigationBars.buttons.element(boundBy: 0).tap()

    }

    /// Data sources: the connected one apart, WHOOP's terms before its connect, Intervals.icu's sheet.
    @MainActor
    private func readDataSources(_ app: XCUIApplication, _ athlete: ScriptedAthlete) {
        let sources = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Data sources'")).firstMatch
        scrollTo(sources, in: app)
        sources.tap()
        XCTAssertTrue(
            app.element(containing: "Strava").waitForExistence(timeout: UITestTimeout.step),
            "The connected source is not listed: \(app.debugDescription)")

        openConnect("WHOOP", in: app)
        XCTAssertTrue(
            app.navigationBars["Before you connect WHOOP"].waitForExistence(timeout: UITestTimeout.step),
            "WHOOP, whose card says a consent is required, opened without its notice: \(app.debugDescription)")
        let proceed = app.buttons["Continue"].firstMatch
        XCTAssertFalse(proceed.isEnabled, "Continue is offered before the notice is accepted.")
        let consent = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'As the owner of this data'"))
            .firstMatch
        XCTAssertTrue(consent.exists, "The notice asks for no consent: \(app.debugDescription)")
        // The switch is drawn at the row's trailing edge; a tap on the row's middle lands on its words.
        if consent.switches.firstMatch.exists {
            consent.switches.firstMatch.tap()
        } else {
            consent.tap()
        }
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: proceed)
        XCTAssertEqual(
            XCTWaiter.wait(for: [enabled], timeout: UITestTimeout.step), .completed,
            "Accepting the notice did not offer Continue.")
        closeSheet(app)

        openConnect("Intervals.icu", in: app)
        XCTAssertTrue(
            app.navigationBars["Connect Intervals.icu"].waitForExistence(timeout: UITestTimeout.step),
            "Intervals.icu did not open its sheet: \(app.debugDescription)")
        closeSheet(app)
        XCTAssertEqual(athlete.count("GET /api/providers") >= 1, true, "The sources were never read from the server.")
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Launches, signs in and opens Settings from the avatar.
    @MainActor
    private func openSettings(_ athlete: ScriptedAthlete) -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        let profile = app.buttons["Profile and settings"]
        XCTAssertTrue(profile.waitForExistence(timeout: UITestTimeout.launch), "Home never opened.")
        profile.tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step), "Settings never opened.")
        return app
    }

    /// Opens the connect sheet of the unconnected source `provider`.
    @MainActor
    private func openConnect(_ provider: String, in app: XCUIApplication) {
        let row = app.buttons["Connect \(provider)"]
        scrollTo(row, in: app)
        XCTAssertTrue(row.exists, "\(provider) is not offered: \(app.debugDescription)")
        row.tap()
    }

    /// Taps Delete, then confirms in the alert.
    @MainActor
    private func confirmDeletion(_ app: XCUIApplication) {
        let submit = app.buttons.matching(NSPredicate(format: "label == 'Delete account'")).allElementsBoundByIndex.last
        if let submit {
            scrollTo(submit, in: app)
            XCTAssertTrue(submit.isEnabled, "Deletion is not offered with the email and a password typed.")
            submit.tap()
        }
        let confirm = app.alerts.buttons["Delete my account"]
        XCTAssertTrue(confirm.waitForExistence(timeout: UITestTimeout.step), "Deletion was not confirmed first.")
        confirm.tap()
    }

    /// Closes the sheet on top with its close button.
    @MainActor
    private func closeSheet(_ app: XCUIApplication) {
        for name in ["Close", "Done"] where app.buttons[name].firstMatch.exists {
            app.buttons[name].firstMatch.tap()
            _ = app.buttons[name].firstMatch.waitForNonExistence(timeout: UITestTimeout.step)
            return
        }
    }

    /// Scrolls the screen until `element` can be tapped, a screen at a time.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        // The screen on top is the last list drawn; a swipe on the app could land on the one under it.
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.collectionViews.element(boundBy: max(app.collectionViews.count - 1, 0)).swipeUp()
        }
    }
}
