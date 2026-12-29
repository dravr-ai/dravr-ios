// ABOUTME: End-to-end test of who speaks in the athlete's own thread: Dravr, with no agent tag; the header alone names the lead.
// ABOUTME: A tap on a reply's byline tells which specialist answered it, from the agent the reply's row names.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ThreadVoiceUITests: XCTestCase {
    /// The specialist an `@mention` hands one turn of the scenario to.
    private static let recoveryAgent = ScriptedPierre.AnsweringAgent(
        id: "c0a80000-0000-4000-8000-0000000000b2", title: "Recovery Agent")
    /// The header, as VoiceOver reads it: the product, then the agent that leads the thread.
    private static let header = "\(ScriptedPierre.productName), \(ScriptedPierre.agentName)"
    /// The reply that specialist wrote.
    private static let mentioned = "Two easy days, then a short run."

    /// In the athlete's own thread the agent is Dravr: every reply and the composer name Dravr with no
    /// "agent" tag. The header names Dravr and, under it, the agent that leads the thread, which is
    /// the only place a specialist's title is on screen. A tap on a
    /// reply's byline tells which specialist answered it, and a reply another specialist answered
    /// says so; a tap away closes it.
    @MainActor
    func testTheOwnThreadSpeaksAsDravrAndTellsWhoAnswered() throws {
        let app = try openThread()

        let threadReply = agentReply(containing: "Answer 0.", in: app)
        let mentionReply = agentReply(containing: Self.mentioned, in: app)
        XCTAssertTrue(
            mentionReply.waitForExistence(timeout: UITestTimeout.step),
            "A reply in the athlete's own thread is not signed Dravr alone: \(app.debugDescription)")
        XCTAssertTrue(threadReply.exists, "The thread's own agent's reply is not signed Dravr alone.")
        XCTAssertTrue(
            app.navigationBars.firstMatch.buttons[Self.header].exists,
            "The header does not name Dravr and the agent that leads: \(app.debugDescription)")
        XCTAssertEqual(
            app.composer.label, "Message to \(ScriptedPierre.productName)", "The composer does not address Dravr.")
        XCTAssertFalse(
            app.scrollViews.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", ScriptedPierre.agentName)
            ).firstMatch.exists,
            "The thread names the agent that leads it outside the header: \(app.debugDescription)")
        XCTAssertFalse(
            app.element(containing: Self.recoveryAgent.title).exists,
            "The specialist's title is on screen before anyone asked for it: \(app.debugDescription)")
        XCTAssertFalse(app.element(containing: ", agent").exists, "A reply or the header still carries the agent tag.")
        auditScreen("Thread, Dravr's voice", in: app)

        tapByline(of: mentionReply, in: app)
        let recovery = app.element("Answered by \(Self.recoveryAgent.title)")
        XCTAssertTrue(
            recovery.waitForExistence(timeout: UITestTimeout.step),
            "A tap on the byline does not tell who answered: \(app.debugDescription)")
        auditScreen("Thread, who answered", in: app)
        tapAway(from: recovery, in: app)
        XCTAssertTrue(recovery.waitForNonExistence(timeout: UITestTimeout.step), "The popover stayed after a tap away.")

        tapByline(of: threadReply, in: app)
        let threadAgent = app.element("Answered by \(ScriptedPierre.agentName)")
        XCTAssertTrue(
            threadAgent.waitForExistence(timeout: UITestTimeout.step),
            "The thread's own agent's reply does not tell who answered: \(app.debugDescription)")
        tapAway(from: threadAgent, in: app)
        XCTAssertTrue(threadAgent.waitForNonExistence(timeout: UITestTimeout.step), "The popover stayed open.")
    }

    // MARK: - Driving the app

    /// Signs in to the athlete's own thread, holding a question its agent answered and one an
    /// `@mention` handed to another specialist.
    @MainActor
    private func openThread() throws -> XCUIApplication {
        let rows =
            ScriptedPierre.history(pairs: 1, now: .now.addingTimeInterval(-Self.historyAge)) + [
                ScriptedPierre.Row(
                    id: "mention-q", role: "user", content: "@recovery How should I rest?",
                    createdAt: .now.addingTimeInterval(-Self.mentionAge)),
                ScriptedPierre.Row(
                    id: "mention-a", role: "assistant", content: Self.mentioned,
                    createdAt: .now.addingTimeInterval(-Self.mentionAge / 2), turnAttemptedWrite: false,
                    answeredBy: Self.recoveryAgent),
            ]
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(rows: rows, turns: [], issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = launchApp(.athlete)
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "The thread never opened.")
        return app
    }

    /// Seconds before now the scripted history ends, and the mention was asked: both today.
    private static let historyAge: TimeInterval = 600
    private static let mentionAge: TimeInterval = 120

    /// The agent's reply whose words contain `text`, signed with the product's name and nothing after it.
    @MainActor
    private func agentReply(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ AND label CONTAINS %@", ScriptedPierre.productName + ", ", text)
            )
            .firstMatch
    }

    /// Taps a reply's byline, its top line, where the avatar and the name are, once the reply is
    /// clear of the bars: at the largest text sizes the first replies sit above the screen.
    @MainActor
    private func tapByline(of reply: XCUIElement, in app: XCUIApplication) {
        let transcript = app.scrollViews.containing(NSPredicate(format: "label CONTAINS %@", "Answer 0.")).firstMatch
        app.scroll(transcript, to: reply, whenAbsent: .towardsStart)
        reply.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: Self.bylineInset, dy: Self.bylineInset)).tap()
    }

    /// Points into a byline from its top-leading corner: inside the avatar at every text size.
    private static let bylineInset: CGFloat = 8

    /// Closes the popover that shows `sentence` with a tap away from it: in the half of the screen
    /// it does not sit in, which at the largest text sizes it can fill the middle of.
    @MainActor
    private func tapAway(from sentence: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch.frame
        let isHigh = sentence.frame.midY < window.midY
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isHigh ? Self.lowTap : Self.highTap)).tap()
    }

    /// Where a tap away lands, as shares of the screen's height: under the bar, or over the dock.
    private static let highTap: CGFloat = 0.2
    private static let lowTap: CGFloat = 0.85
}
