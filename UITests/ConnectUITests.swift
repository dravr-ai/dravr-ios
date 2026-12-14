// ABOUTME: End-to-end test of a provider reconnect in its order: the credentials, the provider's page, then the OAuth.
// ABOUTME: The scripted server refuses the sign-in and has no provider page, so the reconnect ends on Strava's grant.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ConnectUITests: XCTestCase {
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
        defer {
            app.closeSheet(timeout: UITestTimeout.step)
            app.signOut(timeout: UITestTimeout.step)
        }

        let reconnect = app.buttons["Reconnect Strava"]
        app.scroll(app.topList, to: reconnect)
        XCTAssertTrue(reconnect.exists, "The dead Strava card offers no reconnect: \(app.debugDescription)")
        reconnect.tap()

        let email = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Strava email'")).firstMatch
        XCTAssertTrue(
            email.waitForExistence(timeout: UITestTimeout.step),
            "The reconnect did not open on the credentials: \(app.debugDescription)")
        auditScreen("Strava reconnect, credentials", in: app)
        email.tap()
        email.typeText(ScriptedAthlete.email)
        let password = app.secureTextFields.matching(NSPredicate(format: "placeholderValue == 'Password'")).firstMatch
        password.tap()
        password.typeText("strava-password")
        app.buttons["Log In"].tap()

        let authorize = app.buttons["Continue with Strava"]
        XCTAssertTrue(
            authorize.waitForExistence(timeout: UITestTimeout.step),
            "The failed sign-in offers no authorization: \(app.debugDescription)")
        auditScreen("Strava reconnect, sign-in failed", in: app)
        XCTAssertFalse(
            app.buttons["Sign in on Strava's page"].exists, "The provider's page is offered after it failed.")
        XCTAssertTrue(app.buttons["Retry"].exists, "The failed sign-in offers no retry.")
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

    /// Launches, signs in, and opens Settings, then its data sources.
    @MainActor
    private func openDataSources() -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        let profile = app.buttons["Profile and settings"]
        XCTAssertTrue(profile.waitForExistence(timeout: UITestTimeout.launch), "Home never opened.")
        profile.tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step), "Settings never opened.")
        let sources = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Data sources'")).firstMatch
        app.scroll(app.topList, to: sources)
        sources.tap()
        XCTAssertTrue(
            app.navigationBars["Data sources"].waitForExistence(timeout: UITestTimeout.step),
            "Data sources never opened: \(app.debugDescription)")
        auditScreen("Settings, Data sources after reconnecting", in: app)
        return app
    }
}
