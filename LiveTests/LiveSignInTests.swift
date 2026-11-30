// ABOUTME: The hosted sign-in page of a real server: a wrong password is refused on the page, and closing it is no error.
// ABOUTME: The live halves of the React Native app's login/02 and login/07 Maestro flows, on the native app.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class LiveSignInTests: XCTestCase {
    /// The sentence the sign-in screen carries under the wordmark.
    private static let signInSentence = "Sign in to pick up your thread and your plan."
    /// The opening of the notice the sign-in screen shows when a sign-in failed ("Sign-in didn't go
    /// through."), cut before its apostrophe, which the catalogue may write either way.
    private static let signInFailed = "Sign-in didn"

    override func setUp() {
        continueAfterFailure = false
    }

    /// A well-formed but wrong password is refused by the server's own page: no code is issued, so
    /// nothing returns to the app, and closing the page leaves the app signed out on its sign-in
    /// screen with nothing over it.
    @MainActor
    func testAWrongPasswordIsRefusedOnThePageAndClosingItIsNoError() throws {
        let account = try LiveAccount.of(.athlete)
        let app = XCUIApplication.live()
        app.launchSignedOut()

        let browser = app.openHostedPage()
        browser.submitSignIn(email: account.email, password: account.password + "-wrong")
        XCTAssertTrue(
            browser.staticTexts["Sign-in failed"].waitForExistence(timeout: LiveTiming.step),
            "The page did not say the sign-in failed; it shows: \(browser.debugDescription)")
        XCTAssertTrue(
            browser.element(labelled: "Back to sign in").exists, "The refusal offers no way back to the form.")
        XCTAssertFalse(
            app.buttons["Profile and settings"].exists, "A refused password let the athlete through.")

        closePage(browser)
        assertSignedOutWithNothingOver(app)
    }

    /// Closing the page before signing in is not a failure: the app is back on its sign-in screen,
    /// with no alert and the button ready to open the page again.
    @MainActor
    func testClosingThePageReturnsToSignInWithoutAnError() {
        let app = XCUIApplication.live()
        app.launchSignedOut()

        let browser = app.openHostedPage()
        closePage(browser)
        assertSignedOutWithNothingOver(app)
    }

    /// The authentication browser's own close button, which VoiceOver reads as Cancel.
    @MainActor
    private func closePage(_ browser: XCUIApplication) {
        let close = browser.buttons["Cancel"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: LiveTiming.step), "The page offers no way to close it.")
        close.tap()
    }

    @MainActor
    private func assertSignedOutWithNothingOver(_ app: XCUIApplication) {
        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(
            signIn.waitForExistence(timeout: LiveTiming.step), "The app did not return to its sign-in screen.")
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: signIn)
        XCTAssertEqual(
            XCTWaiter.wait(for: [enabled], timeout: LiveTiming.step), .completed,
            "The sign-in button stays disabled after the page closed.")
        XCTAssertTrue(app.staticTexts[Self.signInSentence].exists, "The sign-in screen lost its sentence.")
        XCTAssertEqual(
            app.alerts.count, 0, "Closing the page raised an alert: \(app.alerts.firstMatch.debugDescription)")
        XCTAssertFalse(
            app.element(containing: Self.signInFailed).exists, "Closing the page is reported as a failed sign-in.")
        XCTAssertFalse(app.buttons["Profile and settings"].exists, "The app shows a signed-in shell.")
    }
}
