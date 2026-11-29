// ABOUTME: End-to-end launch test: the built app starts on a simulator, restores no session and offers to sign in.
// ABOUTME: Proves the xcconfig to Info.plist to AppConfiguration chain yields a usable build, and the session root's first screen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class LaunchUITests: XCTestCase {
    /// Seconds allowed for a cold launch on a loaded CI simulator.
    private static let launchTimeout: TimeInterval = 60
    /// Pins the interface language so the assertions below match the English catalog values.
    private static let englishLaunchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    /// A simulator that never signed in holds no session, so the session root lands on sign-in:
    /// the wordmark, the sentence under it and the one button that opens the hosted page.
    @MainActor
    func testLaunchWithoutSessionShowsSignIn() {
        let app = XCUIApplication()
        app.launchArguments += Self.englishLaunchArguments
        app.launch()

        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(
            signIn.waitForExistence(timeout: Self.launchTimeout),
            "The sign-in button never appeared; the app failed to launch, stayed on the wordmark or shows another screen."
        )
        XCTAssertTrue(signIn.isEnabled, "The sign-in button is disabled although no sign-in is under way.")
        XCTAssertTrue(app.staticTexts["Dravr"].exists, "The wordmark is missing from the sign-in screen.")
        XCTAssertTrue(
            app.staticTexts["Sign in to pick up your thread and your plan."].exists,
            "The sign-in screen's sentence is missing."
        )
        XCTAssertFalse(
            app.staticTexts["Dravr can't start"].exists,
            "The misconfigured screen is visible in a build whose configuration should be valid."
        )
    }
}
