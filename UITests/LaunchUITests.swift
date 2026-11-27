// ABOUTME: End-to-end launch test: the built app starts on a simulator and reaches the wordmark screen.
// ABOUTME: Proves the xcconfig to Info.plist to AppConfiguration chain yields a usable build.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class LaunchUITests: XCTestCase {
    /// Seconds allowed for a cold launch on a loaded CI simulator.
    private static let launchTimeout: TimeInterval = 60
    /// Pins the interface language so the assertions below match the English catalog values.
    private static let englishLaunchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    @MainActor
    func testLaunchShowsWordmarkNotMisconfiguration() {
        let app = XCUIApplication()
        app.launchArguments += Self.englishLaunchArguments
        app.launch()

        XCTAssertTrue(
            app.staticTexts["Dravr"].waitForExistence(timeout: Self.launchTimeout),
            "The wordmark never appeared; the app failed to launch or shows the misconfigured screen."
        )
        XCTAssertFalse(
            app.staticTexts["Dravr can't start"].exists,
            "The misconfigured screen is visible in a build whose configuration should be valid."
        )
    }
}
