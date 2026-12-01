// ABOUTME: Closes the sheet on top and signs out at the end of a UI test, so the next launch starts signed out.
// ABOUTME: A signed Debug build keeps its session in the Keychain across launches, so every signed-in test ends here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

extension XCUIApplication {
    /// Closes the sheet on top with the system's confirm or close button, when one is up, and waits
    /// for it to go. A button is tapped only while it can be hit: the hosted sign-in page's close
    /// button is still in the tree while that page slides away, and tapping it then fails the test.
    @MainActor
    func closeSheet(timeout: TimeInterval) {
        for name in ["Done", "Close"] {
            let button = buttons[name].firstMatch
            guard button.exists, button.isHittable else {
                continue
            }
            button.tap()
            _ = button.waitForNonExistence(timeout: timeout)
            return
        }
    }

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
        XCTAssertTrue(
            navigationBars["Settings"].waitForExistence(timeout: timeout), "The avatar did not open Settings.")
        // At the larger text sizes the row is below the fold, and a list draws only what is on screen.
        for _ in 0..<8 where !(signOut.exists && signOut.isHittable) {
            collectionViews.element(boundBy: max(collectionViews.count - 1, 0)).swipeUp()
        }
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
