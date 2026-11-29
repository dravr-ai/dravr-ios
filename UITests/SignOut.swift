// ABOUTME: Ends the session from settings at the end of a UI test, so the next launch starts signed out.
// ABOUTME: A signed Debug build keeps its session in the Keychain across launches, so every signed-in test ends here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

extension XCUIApplication {
    /// Opens settings from the avatar, signs out and confirms, then waits for the sign-in screen.
    @MainActor
    func signOut(timeout: TimeInterval) {
        let profile = buttons["Profile and settings"]
        guard profile.waitForExistence(timeout: timeout) else {
            XCTFail("The profile button is missing, so the session could not be ended.")
            return
        }
        profile.tap()
        let signOut = buttons["Sign Out"].firstMatch
        XCTAssertTrue(signOut.waitForExistence(timeout: timeout), "Settings offer no sign-out.")
        signOut.tap()
        let confirm = buttons.matching(identifier: "Sign Out")
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline, confirm.count < 2 {
            _ = confirm.element(boundBy: 1).waitForExistence(timeout: 1)
        }
        confirm.element(boundBy: confirm.count - 1).tap()
        XCTAssertTrue(buttons["Sign in"].waitForExistence(timeout: timeout), "Signing out did not reach sign-in.")
    }
}
