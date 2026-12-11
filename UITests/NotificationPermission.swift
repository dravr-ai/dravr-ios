// ABOUTME: Answers the system's notification permission prompt that turning a check-in on raises, by waiting for it.
// ABOUTME: The prompt shows once per install, and can show minutes after the tap that asked for it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// The system's notification prompt, as the UI tests that turn a check-in on meet it.
///
/// The prompt can show minutes after the tap that asked for it, so the test waits for the
/// prompt itself and allows it rather than racing it. The system asks once per install, so only
/// the first test of a runner waits; later ones look once. The gate removes the app before its UI
/// tests, so the prompt is due in every run, and one that never shows fails the test that waited:
/// the install's notifications are then not allowed, and simctl refuses every later push to it
/// (exit 211), so the failure belongs to that wait, not to a later push. A run outside the gate, on
/// a simulator that answered the prompt before, fails there too: remove the app first. So does a
/// runner xcodebuild restarted after a crash, which forgets that the prompt was answered.
///
/// `settled` is the one stored static in the UI tests, against AGENTS.md's "no global mutable
/// state": it is the test runner's memory of the system's own once-per-install state, which no
/// API reads (`simctl privacy` and `resetAuthorizationStatus(for:)` have no notifications service).
@MainActor
enum NotificationPermission {
    /// Whether this runner has waited for the prompt once.
    private static var settled = false

    /// Waits for the prompt that the check-in just turned on raised, and allows it. After the first
    /// wait of this runner, only allows a prompt that is up.
    static func allow(timeout: TimeInterval = UITestTimeout.permission) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"].firstMatch
        let waited = !settled
        let shown = settled ? allow.exists : allow.waitForExistence(timeout: timeout)
        settled = true
        guard shown else {
            if waited {
                XCTFail(
                    "The notification prompt never showed in \(Int(timeout)) s, so this install's notifications "
                        + "are not allowed (or a restarted test runner waited for a prompt already answered): "
                        + "\(springboard.debugDescription)")
            }
            return
        }
        allow.tap()
        XCTAssertTrue(
            allow.waitForNonExistence(timeout: UITestTimeout.step),
            "The notification prompt stayed after « Allow »: \(springboard.debugDescription)")
    }
}
