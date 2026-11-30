// ABOUTME: The hosted page of a real server: a wrong password is refused, closing it is no error, an activated browser
// ABOUTME: breaks nothing, and the wait before a page tap passes no missing field. Live halves of RN login/02 and /07.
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

        let page = app.openHostedPage()
        page.submitSignIn(email: account.email, password: account.password + "-wrong")
        assertRefused()
        XCTAssertTrue(
            XCUIApplication.authenticationBrowser.element(labelled: "Back to sign in").exists,
            "The refusal offers no way back to the form.")
        XCTAssertFalse(
            app.buttons["Profile and settings"].exists, "A refused password let the athlete through.")

        closePage(page)
        assertSignedOutWithNothingOver(app)
    }

    /// Closing the page before signing in is not a failure: the app is back on its sign-in screen,
    /// with no alert and the button ready to open the page again.
    @MainActor
    func testClosingThePageReturnsToSignInWithoutAnError() {
        let app = XCUIApplication.live()
        app.launchSignedOut()

        let page = app.openHostedPage()
        closePage(page)
        assertSignedOutWithNothingOver(app)
    }

    /// The failure of Live run 46428225085, forced: the authentication browser's process is
    /// activated over the page, as XCTest did inside a tap there, after which the page answered
    /// accessibility no more ("kAXErrorServerNotFound"). Driven as before, through that process, the
    /// email field could not be typed into (three simulator runs of three). Driven through the
    /// app, the sign-in still goes through to the server's refusal of a wrong password.
    @MainActor
    func testTheSignInGoesThroughAfterTheBrowserIsActivatedOverThePage() throws {
        let account = try LiveAccount.of(.athlete)
        let app = XCUIApplication.live()
        app.launchSignedOut()

        let page = app.openHostedPage()
        XCUIApplication.authenticationBrowser.activate()
        page.submitSignIn(email: account.email, password: account.password + "-wrong")
        assertRefused()

        closePage(page)
        assertSignedOutWithNothingOver(app)
    }

    /// The wait that comes before every tap on the page never waits a missing element into a
    /// pass: a field the server's page does not have is reported unreachable once its time is up,
    /// and the page's own email field, asked the same way, is reachable. Without the first half,
    /// a sign-in that failed for real could be hidden behind the hardening against a browser whose
    /// accessibility stopped answering (`awaitReachable`).
    @MainActor
    func testTheWaitBeforeATapOnThePageNeverPassesAMissingField() {
        let app = XCUIApplication.live()
        app.launchSignedOut()

        let page = app.openHostedPage()
        let started = Date.now
        XCTAssertFalse(
            page.awaitReachable(page.webViews.textFields["Not on the page"], timeout: Self.missingFieldWait),
            "A field the page does not have was reported reachable.")
        XCTAssertGreaterThanOrEqual(
            Date.now.timeIntervalSince(started), Self.missingFieldWait,
            "The wait gave up on the missing field before its time was up.")
        XCTAssertTrue(
            page.awaitReachable(page.webViews.textFields["Email"], timeout: LiveTiming.step),
            "The page's own email field was reported unreachable.")

        closePage(page)
        assertSignedOutWithNothingOver(app)
    }

    /// How long the self-check waits for the field the page does not have.
    private static let missingFieldWait: TimeInterval = 5

    /// The page says the sign-in failed. Read in the authentication browser's tree, which is only
    /// read: the keychain's offer to save the password can come up over the page, and in the
    /// app's tree that alert hides the page's text, while the browser's tree still carries it.
    @MainActor
    private func assertRefused() {
        let browser = XCUIApplication.authenticationBrowser
        XCTAssertTrue(
            browser.staticTexts["Sign-in failed"].waitForExistence(timeout: LiveTiming.step),
            "The page did not say the sign-in failed; it shows: \(browser.debugDescription)")
    }

    /// The authentication browser's own close button, which VoiceOver reads as Cancel.
    @MainActor
    private func closePage(_ page: XCUIApplication) {
        let close = page.buttons["Cancel"].firstMatch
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
