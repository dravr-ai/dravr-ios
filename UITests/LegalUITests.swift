// ABOUTME: End-to-end test of the Terms and Privacy Policy gate: an account that owes a first acceptance accepts and lands home.
// ABOUTME: The button waits for the box; the acceptance posts the shown versions from iOS, and the product opens without a new sign-in.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class LegalUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// An account that owes its first acceptance meets the gate after sign-in, with no way into
    /// the product; ticking the box enables the button, accepting posts the versions shown, and
    /// the app opens home on the same session.
    @MainActor
    func testOutstandingAccountAcceptsTheTermsAndLandsHome() throws {
        let athlete = try serveAthlete(standing: .legalOutstanding)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()

        XCTAssertTrue(
            app.element("Before you continue").waitForExistence(timeout: UITestTimeout.launch),
            "An account that owes an acceptance did not land on the gate: \(app.debugDescription)")
        XCTAssertTrue(app.element(containing: "To use Dravr, read its Terms").exists, "The gate does not say why.")
        XCTAssertFalse(app.composer.exists, "The thread was reachable behind the gate.")
        XCTAssertTrue(app.buttons["Sign Out"].exists, "Sign-out is not reachable from the gate.")

        let accept = app.buttons["Agree and continue"]
        XCTAssertTrue(accept.waitUntilHittable(), "The accept button stayed covered after the hosted page closed.")
        waitFor(
            accept, NSPredicate(format: "enabled == false"), in: app,
            "The accept button is enabled before the box is ticked.")
        auditScreen("Terms gate", in: app)
        // The box carries the toggle trait, so it is read as a switch, not a button.
        let box = app.switches["legal.agree"]
        XCTAssertTrue(box.exists, "The required box is missing: \(app.debugDescription)")
        box.tap()
        waitFor(
            accept, NSPredicate(format: "enabled == true"), in: app, "Ticking the box did not enable the accept button."
        )
        auditScreen("Terms gate, box ticked", in: app)
        accept.tap()

        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.step),
            "An accepted account did not open home: \(app.debugDescription)")
        let posted = try XCTUnwrap(athlete.bodies(of: "POST", ScriptedAthlete.legalAcceptPath).first)
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(posted.utf8)) as? [String: Any])
        XCTAssertEqual(body["terms_version"] as? String, ScriptedLegal.version)
        XCTAssertEqual(body["privacy_version"] as? String, ScriptedLegal.version)
        XCTAssertEqual(body["age_16_plus"] as? Bool, true)
        XCTAssertEqual(body["surface"] as? String, ScriptedAthlete.legalSurface)
        XCTAssertEqual(athlete.count("POST /api/auth/logout"), 0, "Accepting ended the session.")
        app.signOut(timeout: UITestTimeout.step)
    }

    /// An account that existed before the Terms were required is asked to agree over a product it
    /// keeps: the notice says neither that the documents changed nor a day to meet, and closing it
    /// opens home.
    @MainActor
    func testAnExistingAccountIsAskedWithoutAChangeOrADay() throws {
        _ = try serveAthlete(standing: .legalAsked)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }

        XCTAssertTrue(
            app.element("Before you continue").waitForExistence(timeout: UITestTimeout.launch),
            "An existing account was not asked: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(containing: "Take a moment to read Dravr's Terms").exists,
            "The notice does not ask: \(app.debugDescription)")
        XCTAssertFalse(app.element(containing: "have changed").exists, "The notice says the documents changed.")
        XCTAssertFalse(app.element(containing: "take effect on").exists, "The notice names a day to meet.")
        auditScreen("Terms asked of an existing account", in: app)

        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitUntilHittable(), "The notice offers no close: \(app.debugDescription)")
        close.tap()
        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.step),
            "Closing the notice did not leave home: \(app.debugDescription)")
    }
}
