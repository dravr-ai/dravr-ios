// ABOUTME: Taps a way to write to Dravr support and checks where it leads on a simulator, which has no mail app.
// ABOUTME: The app says so in an alert naming the address to write to; the test reads it and closes it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

extension XCTestCase {
    /// The address every way to support writes to.
    static let supportAddress = "support@dravr.ai"

    /// Taps `button`, which starts a new email to support. A simulator has no mail app, so nothing
    /// takes the email: the app's alert must say so and name the address, and its OK closes it on
    /// the screen the button is on. `audit` names the alert's screenshot, when it is the first.
    @MainActor
    func assertSupportMailFallsBackToTheAddress(
        from button: XCUIElement, in app: XCUIApplication, audit: String? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            button.waitUntilHittable(), "Support cannot be reached: \(app.debugDescription)", file: file, line: line)
        button.tap()
        let alert = app.alerts["Couldn't start an email"]
        XCTAssertTrue(
            alert.waitForExistence(timeout: UITestTimeout.step),
            "With no mail app, writing to support says nothing: \(app.debugDescription)", file: file, line: line)
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", Self.supportAddress)).firstMatch.exists,
            "The alert does not give the address to write to: \(alert.debugDescription)", file: file, line: line)
        if let audit {
            auditScreen(audit, in: app)
        }
        alert.buttons["OK"].tap()
        XCTAssertTrue(
            alert.waitForNonExistence(timeout: UITestTimeout.step), "The alert did not close.", file: file, line: line)
    }
}
