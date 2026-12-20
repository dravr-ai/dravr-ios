// ABOUTME: End-to-end test of the coach's draft card in Léa's private lane, held inside the screen at the largest text size.
// ABOUTME: What the card says and sends (publish, Later, a failed publish) is DravrChat's PlanDraftModelTests and PlanDraftClientTests.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachDraftUITests: XCTestCase {
    /// At the largest accessibility text size, both answers stay inside the screen.
    @MainActor
    func testDraftCardHoldsAtTheLargestTextSize() throws {
        _ = try serveCoach()
        let app = launchCoach(arguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        defer { app.navigationBars.buttons["BackButton"].tap() }

        let publish = openDraft(app)
        auditScreen("Draft card, largest text", in: app)
        let later = app.buttons["Later"]
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(publish.frame), "Propose to Léa \(publish.frame) runs past the screen \(screen).")
        app.scroll(app.scrollViews.firstMatch, to: later)
        XCTAssertTrue(later.waitUntilHittable(), "Later cannot be reached: \(app.debugDescription)")
        XCTAssertTrue(screen.contains(later.frame), "Later \(later.frame) runs past the screen \(screen).")
    }

    // MARK: - Steps

    /// Opens Léa's room and waits for the draft card in her private lane; returns its publish button.
    @MainActor
    private func openDraft(_ app: XCUIApplication) -> XCUIElement {
        openAthlete(app, "Léa")
        XCTAssertTrue(
            app.element(containing: "Proposed changes for Léa").waitForExistence(timeout: UITestTimeout.step),
            "The private lane shows no draft card: \(app.debugDescription)")
        let publish = app.buttons["Propose to Léa"]
        app.scroll(app.scrollViews.firstMatch, to: publish)
        XCTAssertTrue(publish.waitUntilHittable(), "Propose to Léa cannot be pressed: \(app.debugDescription)")
        return publish
    }
}
