// ABOUTME: End-to-end tests of the coach's draft card in Léa's private lane: Propose to Léa publishes, Later keeps it for later.
// ABOUTME: Also a publish that fails and says why, and the card held inside the screen at the largest text size.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachDraftUITests: XCTestCase {
    /// The agent's draft shows the date it changes, with what it holds instead of the plan; opening
    /// the room writes nothing, and « Propose to Léa » publishes without overwriting and says what
    /// reached her.
    @MainActor
    func testDraftCardPublishesOnTheCoachsTap() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }
        defer { app.navigationBars.buttons["BackButton"].tap() }

        let publish = openDraft(app)
        auditScreen("Draft card", in: app)
        XCTAssertTrue(
            app.element(containing: "Threshold 3 × 8 min instead of Easy run, 40 min").exists,
            "The card does not say what the draft changes: \(app.debugDescription)")
        XCTAssertEqual(coach.writes, 0, "Opening the room wrote to the draft.")

        publish.tap()
        waitUntil("Propose to Léa never reached the server.") {
            coach.bodies(of: "POST", Self.publishPath).contains { $0.contains("\"overwrite_athlete_changes\":false") }
        }
        XCTAssertTrue(
            app.element(containing: "Published. Léa has been notified.").waitForExistence(timeout: UITestTimeout.step),
            "The publish is not confirmed: \(app.debugDescription)")
        auditScreen("Draft card, published", in: app)
        XCTAssertTrue(
            app.element(containing: "Not on Léa's calendar").exists, "What the calendar got is not said.")
        XCTAssertFalse(app.buttons["Propose to Léa"].exists, "The card still offers to publish a published draft.")
        XCTAssertEqual(
            coach.count("POST \(Self.revertPath)") + coach.count("POST \(Self.revertAddedPath)"), 0,
            "Publishing also put the plan back.")
    }

    /// « Later » sets the proposal aside without writing anything: no publish and no revert reach
    /// the server, the draft stays as the coach left it, and the card says Léa's plan stays as it is.
    @MainActor
    func testLaterSetsTheProposalAside() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }
        defer { app.navigationBars.buttons["BackButton"].tap() }

        _ = openDraft(app)
        let later = app.buttons["Later"]
        XCTAssertTrue(later.waitUntilHittable(), "The card offers no Later: \(app.debugDescription)")
        later.tap()
        XCTAssertTrue(
            app.element(containing: "Set aside · Léa's plan stays as it is.").waitForExistence(
                timeout: UITestTimeout.step),
            "Setting the proposal aside is not confirmed: \(app.debugDescription)")
        auditScreen("Draft card, set aside", in: app)
        XCTAssertEqual(coach.count("POST \(Self.publishPath)"), 0, "Later published the draft.")
        XCTAssertEqual(
            coach.count("POST \(Self.revertPath)") + coach.count("POST \(Self.revertAddedPath)"), 0,
            "Later discarded the proposal instead of keeping it.")
        XCTAssertFalse(app.buttons["Later"].exists, "The card still offers Later once set aside.")
    }

    /// A publish the server cannot take says nothing reached Léa and why, and keeps both answers.
    @MainActor
    func testFailedPublishSaysWhy() throws {
        let coach = try serveCoach(publish: .unavailable)
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }
        defer { app.navigationBars.buttons["BackButton"].tap() }

        openDraft(app).tap()
        waitUntil("Propose to Léa never reached the server.") {
            coach.count("POST \(Self.publishPath)") == 1
        }
        XCTAssertTrue(
            app.element(containing: "Nothing was sent to Léa.").waitForExistence(timeout: UITestTimeout.step),
            "The failed publish is not said: \(app.debugDescription)")
        auditScreen("Draft card, failed publish", in: app)
        XCTAssertTrue(
            app.element(containing: "temporarily unavailable").exists, "The failed publish gives no reason.")
        XCTAssertTrue(app.buttons["Propose to Léa"].exists, "A failed publish took the answers away.")
        XCTAssertTrue(app.buttons["Later"].exists, "A failed publish took the answers away.")
    }

    /// At the largest accessibility text size, both answers stay inside the screen.
    @MainActor
    func testDraftCardHoldsAtTheLargestTextSize() throws {
        _ = try serveCoach()
        let app = launchCoach(arguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        defer { app.signOut(timeout: UITestTimeout.step) }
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

    private static let publishPath =
        "/api/chat/conversations/\(ScriptedCoach.leaWorkThreadID)/subject-plan/publish"
    private static let revertAddedPath =
        "/api/chat/conversations/\(ScriptedCoach.leaWorkThreadID)/subject-plan/draft/dates/"
        + "\(ScriptedCoach.addedDate)/revert"
    private static let revertPath =
        "/api/chat/conversations/\(ScriptedCoach.leaWorkThreadID)/subject-plan/draft/dates/"
        + "\(ScriptedCoach.proposedDate)/revert"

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

extension ScriptedCoach {
    /// How many writes reached Léa's draft: a publish or a revert.
    var writes: Int {
        requests.filter { $0.hasPrefix("POST") && $0.contains("/subject-plan") }.count
    }
}
