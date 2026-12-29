// ABOUTME: End-to-end test of the athlete's own thread before its first message: what it is for, and the server's starters.
// ABOUTME: A tapped starter sends its postback, and the thread goes on from the words it stands for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ThreadStartUITests: XCTestCase {
    /// The athlete's own thread with no message says what it is for and offers the starters the
    /// server ranks for them, read once; a tap sends the starter's postback, the thread shows the
    /// words it stands for and the reply, and the starters give way to the conversation.
    @MainActor
    func testAnEmptyOwnThreadOffersTheServersStarters() throws {
        let reply = "Let's finish your profile: what are you training for?"
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(
            rows: [], turns: [.reply(reply, hold: nil, slices: 2, pace: .milliseconds(50))], issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = launchApp(.athlete)
        app.openTab("Dravr")

        let first = app.buttons[ScriptedPierre.starters[0].label]
        XCTAssertTrue(
            first.waitForExistence(timeout: UITestTimeout.launch),
            "The empty thread offers no starter: \(app.debugDescription)")
        XCTAssertTrue(app.element("Ask Dravr about your training").exists, "The empty thread has no heading.")
        XCTAssertTrue(
            app.element("Dravr reads your training and answers here.").exists,
            "The empty thread does not say what it is for.")
        for starter in ScriptedPierre.starters.dropFirst() {
            XCTAssertTrue(app.buttons[starter.label].exists, "The starter \"\(starter.label)\" is missing.")
        }
        XCTAssertFalse(
            app.element(containing: "Nothing here yet").exists, "The own thread still shows the bare empty state.")
        XCTAssertEqual(
            pierre.requests.count { $0 == "GET /api/chat/starters" }, 1, "The starters were not read exactly once.")
        auditScreen("Personal thread, empty, with the server's starters", in: app)

        first.tap()
        XCTAssertTrue(
            app.element(containing: reply).waitForExistence(timeout: UITestTimeout.step),
            "The starter's turn was never answered: \(app.debugDescription)")
        XCTAssertEqual(
            pierre.sent, [ScriptedPierre.postback(ofStarterAt: 0)], "The tap did not send the starter's postback.")
        XCTAssertTrue(
            app.element(containing: ScriptedPierre.starters[0].label).exists,
            "The thread does not show the words the starter stands for.")
        XCTAssertFalse(
            app.buttons[ScriptedPierre.starters[1].label].exists, "The starters stayed once the thread began.")
        auditScreen("Personal thread, begun from a starter", in: app)
    }
}
