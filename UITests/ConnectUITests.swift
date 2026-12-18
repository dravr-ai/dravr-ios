// ABOUTME: End-to-end test of a provider reconnect in its order: the credentials, the provider's page, then the OAuth.
// ABOUTME: The scripted server refuses the sign-in and has no provider page, so the reconnect ends on Strava's grant.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ConnectUITests: XCTestCase {
    /// Why the credentials form asks for Strava's account, and what happens to what is typed.
    private static let why = "To read your Strava data, Dravr signs in to Strava with the details you enter below."
    private static let reassurance =
        "Your credentials are encrypted at rest and used only to fetch your activity data."

    /// A dead Strava connection reconnects in the platform's order. The credentials are refused as
    /// a sign-in that could not complete, so the provider's own page is tried at once; the
    /// sign-in service cannot say where that page is, so the failure offers Strava's authorization
    /// and no second try of the page. The authorization starts marked as following a failed
    /// sign-in, goes through, and the card reads connected.
    @MainActor
    func testARefusedSignInEndsOnTheStravaAuthorization() throws {
        let athlete = try serveAthlete()
        athlete.breakStrava()
        let app = openDataSources()

        let reconnect = app.buttons["Reconnect Strava"]
        app.scroll(app.topList, to: reconnect)
        XCTAssertTrue(reconnect.exists, "The dead Strava card offers no reconnect: \(app.debugDescription)")
        reconnect.tap()

        let email = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Strava email'")).firstMatch
        XCTAssertTrue(
            email.waitForExistence(timeout: UITestTimeout.step),
            "The reconnect did not open on the credentials: \(app.debugDescription)")
        auditScreen("Strava reconnect, credentials", in: app)
        assertIntroducesTheCredentials(above: email, in: app)
        email.tap()
        email.typeText(ScriptedAthlete.email)
        let password = app.secureTextFields.matching(NSPredicate(format: "placeholderValue == 'Password'")).firstMatch
        password.tap()
        password.typeText("strava-password")
        app.buttons["Sign in"].tap()

        let authorize = app.buttons["Authorize with Strava"]
        XCTAssertTrue(
            authorize.waitForExistence(timeout: UITestTimeout.step),
            "The failed sign-in offers no authorization: \(app.debugDescription)")
        auditScreen("Strava reconnect, sign-in failed", in: app)
        assertNamesWhatFailedAndItsWaysOn(in: app)
        XCTAssertEqual(athlete.count("POST /api/providers/sciotte/login"), 1, "The credentials were not sent once.")
        let logins = athlete.bodies(of: "POST", "/api/providers/sciotte/login")
        XCTAssertTrue(logins.allSatisfy { $0.contains("\"target\":\"strava\"") }, "The sign-in was not for Strava.")
        XCTAssertEqual(
            athlete.count("GET /api/providers/browser-signin"), 1,
            "The provider's page was not tried after the refusal.")
        authorize.tap()

        // The authorization opens a system web page, as the sign-in does: on a loaded CI simulator its
        // web process alone took 11 s to start, and the page 19 s to come back (run 48891441543).
        XCTAssertTrue(
            app.element("Your Strava data is now available").waitForExistence(timeout: UITestTimeout.launch),
            "The authorization did not end connected: \(app.debugDescription)")
        auditScreen("Strava reconnect, connected", in: app)
        XCTAssertEqual(athlete.stravaCard, .reauthorized, "Strava's authorization page was never opened.")
        let starts = athlete.queries(of: "/api/oauth/mobile/init/strava")
        XCTAssertEqual(starts.count, 1, "The authorization did not start once.")
        XCTAssertEqual(
            starts.first?["sign_in_blocked"], "true", "The authorization does not say the sign-in before it failed.")
        XCTAssertFalse(app.buttons["Reconnect Strava"].exists, "The card still asks for a reconnect.")
    }

    /// Every data source shows a tile no other source shares: its provider's own mark where its
    /// brand rules allow one, its initial otherwise. A tile is decoration beside the written name.
    @MainActor
    func testEveryDataSourceShowsItsOwnTile() throws {
        _ = try serveAthlete()
        let app = openDataSources(audit: "Data sources, provider marks")

        for name in ["Strava", "Garmin", "TrainingPeaks", "COROS", "WHOOP", "Intervals.icu", "Wahoo"] {
            XCTAssertTrue(app.element(containing: name).exists, "No row names \(name): \(app.debugDescription)")
        }
        // What VoiceOver reads of a row: the connected card's one text, the others' buttons. The
        // test tree still lists a hidden image under its row, so the rows are read, not the images.
        let spoken = NSPredicate(
            format: "label MATCHES %@", ".*provider(Strava|TrainingPeaks|Coros|Whoop|Intervals).*")
        XCTAssertEqual(app.staticTexts.matching(spoken).count, 0, "A row reads its mark out.")
        XCTAssertEqual(app.buttons.matching(spoken).count, 0, "A connect button reads its mark out.")
        XCTAssertTrue(app.buttons["Connect WHOOP"].exists, "WHOOP's row is not named for WHOOP alone.")
    }

    /// Asserts that the failure says what failed and why, and names each way on for what it does:
    /// the authorization with what it means, a retry of the password, and no second try of the page.
    @MainActor
    private func assertNamesWhatFailedAndItsWaysOn(in app: XCUIApplication) {
        // The title and the reason are one element, read together.
        let failure = app.element(containing: "Couldn't sign in to Strava")
        XCTAssertTrue(failure.exists, "The failure does not say what failed.")
        XCTAssertTrue(
            failure.label.contains("Strava's sign-in page couldn't be used."), "The failure does not say why.")
        XCTAssertTrue(
            app.element("You'll sign in on Strava and approve Dravr there.").exists,
            "The authorization does not say what it does.")
        XCTAssertFalse(
            app.buttons["Sign in on Strava's page"].exists, "The provider's page is offered after it failed.")
        XCTAssertTrue(
            app.buttons["Try again with your password"].exists, "The failed sign-in offers no retry of the password.")
        XCTAssertFalse(app.buttons["Retry"].exists, "A retry does not say what it tries again.")
    }

    /// Asserts that the credentials form says why it asks and what happens to the credentials, both
    /// above `field`, its first field.
    @MainActor
    private func assertIntroducesTheCredentials(above field: XCUIElement, in app: XCUIApplication) {
        let intro = app.element(containing: Self.why)
        XCTAssertTrue(intro.exists, "The form does not say why it asks for the Strava account.")
        XCTAssertTrue(
            app.element(containing: Self.reassurance).exists, "The form does not say what happens to the credentials.")
        XCTAssertLessThan(intro.frame.maxY, field.frame.minY, "The reason sits under the fields.")
        XCTAssertFalse(app.buttons["Log In"].exists, "The form still says Log In.")
    }

    /// Launches, signs in, and opens Settings, then its data sources, whose screenshot is `audit`.
    @MainActor
    private func openDataSources(audit: String = "Settings, Data sources after reconnecting") -> XCUIApplication {
        let app = launchApp(.athlete)
        app.openSettingsFromHome()
        let sources = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Data sources'")).firstMatch
        app.scroll(app.topList, to: sources)
        sources.tap()
        XCTAssertTrue(
            app.navigationBars["Data sources"].waitForExistence(timeout: UITestTimeout.step),
            "Data sources never opened: \(app.debugDescription)")
        auditScreen(audit, in: app)
        return app
    }
}
