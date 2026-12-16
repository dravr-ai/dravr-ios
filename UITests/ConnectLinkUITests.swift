// ABOUTME: End-to-end tests of the connect link, `dravr://connect/<provider>`: the card's consents, then the provider's page.
// ABOUTME: Signed in, signed out, as a coach, opened again, on a card already connected, and naming no sign-in: each is said.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ConnectLinkUITests: XCTestCase {
    private static let garminLink = "dravr://connect/garmin"
    private static let stravaLink = "dravr://connect/strava"
    /// The start of Garmin's AI consent's label, which its hint follows in the same element.
    private static let garminAIConsent = "Let my AI agent read my Garmin data"
    /// The data sources' notice line, as `DataSourcesScreen.noticeIdentifier` names it.
    private static let noticeIdentifier = "dataSources.notice"
    /// The title of the consents Garmin offers before its sign-in.
    private static let garminConsents = "Before you connect Garmin"
    /// The title of the sign-in sheet while it shows the provider's own page.
    private static let garminPage = "Garmin sign-in page"
    private static let stravaPage = "Strava sign-in page"
    /// What the sheet asks beside Garmin's page, whose session ends within hours without its box.
    private static let rememberAsk =
        "On Garmin's page, tick \"Remember Me\". If Garmin asks for a security code, tick \"Remember this browser\" too."
    /// The scripted provider page's route, counted for each load.
    private static let pageRoute = "GET \(ScriptedAthlete.providerPagePath)"
    /// How long a sheet that must not open is given to open anyway.
    private static let settle: TimeInterval = 3

    override func setUp() {
        continueAfterFailure = false
    }

    /// A signed-in athlete's Garmin link opens the data sources on Garmin's consents, then Garmin's
    /// own page, and never the credentials form.
    @MainActor
    func testAGarminLinkOpensItsConsentsThenItsPage() throws {
        let athlete = try serveAthlete()
        athlete.offerProviderPage()
        let app = launchSignedIn()
        defer { app.signOut(timeout: UITestTimeout.step) }

        try open(Self.garminLink)
        assertConsents(in: app)
        auditScreen("Connect link, Garmin consents", in: app)
        let proceed = app.buttons["Continue"].firstMatch
        XCTAssertTrue(proceed.waitUntilHittable(), "The consents offer no continue: \(app.debugDescription)")
        proceed.tap()

        let page = app.navigationBars[Self.garminPage]
        assertPage(page, in: app)
        XCTAssertTrue(
            app.staticTexts[Self.rememberAsk].waitUntilHittable(),
            "Garmin's page does not ask to tick its box: \(app.debugDescription)")
        XCTAssertFalse(app.secureTextFields.firstMatch.exists, "The credentials form showed on the way to the page.")
        XCTAssertEqual(athlete.count("POST /api/providers/sciotte/login"), 0, "Credentials were sent.")
        XCTAssertEqual(athlete.count("GET /api/providers/browser-signin"), 1, "The page was not looked up once.")
        auditScreen("Connect link, Garmin's page", in: app)
        close(page, in: app)
        auditScreen("Connect link, data sources behind Garmin's sign-in", in: app)
        closeDataSources(in: app)
    }

    /// A link opened before sign-in is held through it: once the account's home is there, the
    /// data sources open on Garmin's consents.
    @MainActor
    func testALinkOpenedSignedOutOpensOnceSignedIn() throws {
        _ = try serveAthlete()
        let app = XCUIApplication.english()
        app.launch()
        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitUntilHittable(timeout: UITestTimeout.launch), "No sign-in offered.")

        try open(Self.garminLink)
        XCTAssertFalse(
            app.navigationBars["Data sources"].waitForExistence(timeout: Self.settle),
            "The link opened over the sign-in screen: \(app.debugDescription)")
        XCTAssertTrue(signIn.waitUntilHittable(), "The link took the sign-in away: \(app.debugDescription)")
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }

        assertConsents(in: app)
        auditScreen("Connect link after sign-in, Garmin consents", in: app)
        close(app.navigationBars[Self.garminConsents], in: app)
        auditScreen("Connect link after sign-in, data sources", in: app)
        closeDataSources(in: app)
    }

    /// A link to a card already connected opens the data sources saying so.
    @MainActor
    func testALinkToAConnectedCardSaysItIsConnected() throws {
        _ = try serveAthlete()
        let app = launchSignedIn()
        defer { app.signOut(timeout: UITestTimeout.step) }

        try open(Self.stravaLink)
        XCTAssertTrue(
            app.navigationBars["Data sources"].waitUntilHittable(timeout: UITestTimeout.launch),
            "The link did not open the data sources: \(app.debugDescription)")
        assertNotice("Strava is connected.", in: app)
        XCTAssertFalse(app.secureTextFields.firstMatch.exists, "A connected card opened a sign-in.")
        auditScreen("Connect link, card already connected", in: app)
        closeDataSources(in: app)
    }

    /// A link to a provider the app runs no sign-in for opens the data sources saying the data
    /// source is not offered, and opens no sign-in.
    @MainActor
    func testALinkNamingNoSignInSaysItIsNotOffered() throws {
        _ = try serveAthlete()
        let app = launchSignedIn()
        defer { app.signOut(timeout: UITestTimeout.step) }

        try open("dravr://connect/whoop")
        XCTAssertTrue(
            app.navigationBars["Data sources"].waitUntilHittable(timeout: UITestTimeout.launch),
            "A link naming no sign-in did not open the data sources: \(app.debugDescription)")
        assertNotice("This data source isn't available for your account.", in: app)
        // Nothing opens over the data sources: their bar stays the one that can be tapped.
        XCTAssertFalse(
            app.navigationBars["Data sources"].waitForNonExistence(timeout: Self.settle),
            "The data sources closed under a link naming no sign-in.")
        XCTAssertTrue(app.navigationBars["Data sources"].isHittable, "A link naming no sign-in opened a sheet.")
        XCTAssertFalse(app.secureTextFields.firstMatch.exists, "A link naming no sign-in opened a sign-in.")
        auditScreen("Connect link, data source not offered", in: app)
        closeDataSources(in: app)
    }

    /// The same link opened again while its consents are up starts its connect again: the
    /// consents come back unticked.
    @MainActor
    func testTheSameLinkOpenedAgainOverItsConsentsStartsAgain() throws {
        _ = try serveAthlete()
        let app = launchSignedIn()
        defer { app.signOut(timeout: UITestTimeout.step) }

        try open(Self.garminLink)
        assertConsents(in: app)
        let consent = aiConsent(in: app)
        XCTAssertTrue(consent.waitUntilHittable(), "Garmin's consents offer no AI switch: \(app.debugDescription)")
        flip(consent)
        XCTAssertTrue(waitUntil("The AI consent did not tick.") { consent.value as? String == "1" })

        try open(Self.garminLink)
        assertConsents(in: app)
        let fresh = aiConsent(in: app)
        XCTAssertTrue(fresh.waitUntilHittable(), "The consents opened again offer no AI switch.")
        XCTAssertTrue(
            waitUntil("The link opened again kept the first consents' tick.") { fresh.value as? String == "0" })
        auditScreen("Connect link opened again, Garmin consents", in: app)
        close(app.navigationBars[Self.garminConsents], in: app)
        closeDataSources(in: app)
    }

    /// The Strava link opened again while Strava's page is up loads the page again: a new sign-in.
    @MainActor
    func testTheSameLinkOpenedAgainOverItsPageStartsAgain() throws {
        let athlete = try serveAthlete()
        athlete.breakStrava()
        athlete.offerProviderPage()
        let app = launchSignedIn()
        defer { app.signOut(timeout: UITestTimeout.step) }

        try open(Self.stravaLink)
        let page = app.navigationBars[Self.stravaPage]
        assertPage(page, in: app)
        XCTAssertEqual(athlete.count(Self.pageRoute), 1, "Strava's page did not load once.")
        let asks = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Remember Me"))
        XCTAssertEqual(asks.count, 0, "Strava's page asks for a box only Garmin's has.")

        try open(Self.stravaLink)
        XCTAssertTrue(
            waitUntil("The link opened again did not load Strava's page again.") {
                athlete.count(Self.pageRoute) == 2
            })
        assertPage(page, in: app)
        XCTAssertFalse(app.secureTextFields.firstMatch.exists, "The credentials form showed.")
        XCTAssertEqual(athlete.count("POST /api/providers/sciotte/login"), 0, "Credentials were sent.")
        auditScreen("Connect link opened again, Strava's page", in: app)
        close(page, in: app)
        closeDataSources(in: app)
    }

    /// A coach's account opens the link as an athlete's does: its own data sources, on Garmin's consents.
    @MainActor
    func testACoachOpensTheLinkToo() throws {
        _ = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        try open(Self.garminLink)
        assertConsents(in: app)
        auditScreen("Connect link, coach, Garmin consents", in: app)
        close(app.navigationBars[Self.garminConsents], in: app)
        auditScreen("Connect link, coach, data sources", in: app)
        closeDataSources(in: app)
    }

    /// Launches and signs the scripted athlete in, and waits for home.
    @MainActor
    private func launchSignedIn() -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        app.waitForAthleteHome()
        return app
    }

    /// Asserts the data sources opened, with Garmin's consents over them and no credentials form.
    @MainActor
    private func assertConsents(in app: XCUIApplication) {
        XCTAssertTrue(
            app.navigationBars[Self.garminConsents].waitForExistence(timeout: UITestTimeout.launch),
            "The link did not open Garmin's consents: \(app.debugDescription)")
        XCTAssertTrue(app.navigationBars[Self.garminConsents].waitUntilHittable(), "Garmin's consents are covered.")
        XCTAssertFalse(app.secureTextFields.firstMatch.exists, "The credentials form showed.")
    }

    /// Garmin's AI consent switch, found by the start of its label.
    @MainActor
    private func aiConsent(in app: XCUIApplication) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", Self.garminAIConsent)).firstMatch
    }

    /// Asserts the data sources' notice line says `sentence`, read once by its identifier.
    @MainActor
    private func assertNotice(_ sentence: String, in app: XCUIApplication) {
        let notice = app.descendants(matching: .any).matching(identifier: Self.noticeIdentifier).firstMatch
        XCTAssertTrue(notice.waitUntilHittable(), "The data sources show no notice: \(app.debugDescription)")
        XCTAssertEqual(notice.label, sentence, "The notice does not say \"\(sentence)\".")
    }

    /// Flips the consent whose row is `row` from its switch: the row's middle is its words, which
    /// a toggle does not answer, and the switch is drawn at the row's trailing edge.
    @MainActor
    private func flip(_ row: XCUIElement) {
        let control = row.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
    }

    /// Asserts the sign-in sheet whose bar is `page` shows the provider's page, loaded.
    @MainActor
    private func assertPage(_ page: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(
            page.waitUntilHittable(timeout: UITestTimeout.launch),
            "The link did not reach the provider's page: \(app.debugDescription)")
        XCTAssertTrue(
            app.staticTexts[ScriptedAthlete.providerPageHeading].waitUntilHittable(timeout: UITestTimeout.launch),
            "The provider's page was not loaded: \(app.debugDescription)")
    }

    /// Closes the sheet whose bar is `bar` with its own close button.
    @MainActor
    private func close(_ bar: XCUIElement, in app: XCUIApplication) {
        let close = bar.buttons["Close"]
        XCTAssertTrue(close.waitUntilHittable(), "\(bar) offers no close: \(app.debugDescription)")
        close.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: UITestTimeout.step), "\(bar) stayed after it was closed.")
    }

    /// Closes the data sources the link opened.
    @MainActor
    private func closeDataSources(in app: XCUIApplication) {
        close(app.navigationBars["Data sources"], in: app)
    }
}
