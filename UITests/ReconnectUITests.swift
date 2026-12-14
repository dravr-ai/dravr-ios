// ABOUTME: End-to-end tests of the reconnect card under a reply: its label, its one sentence, and no written-out link.
// ABOUTME: Runs a turn for each shape the server sends: prose that repeats the block, prose of its own, and no prose.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ReconnectUITests: XCTestCase {
    private static let why = "Your Garmin connection has expired"
    private static let after = "Once reconnected, ask me again."
    private static let sentence = "\(why). Reconnect here:\n\n\(ScriptedPierre.reconnectLink)\n\n\(after)"
    private static let label = "Reconnect Garmin"

    /// The reply repeats the block's sentence: it is on screen once, around the button.
    @MainActor
    func testARepeatedSentenceIsDrawnOnce() throws {
        let app = try openThread(content: Self.sentence)
        defer { app.signOut(timeout: UITestTimeout.step) }

        assertCard(in: app, sentences: 1)
        auditScreen("Thread, reconnect card under a repeated sentence", in: app)
        XCTAssertTrue(app.element(Self.after).exists, "The card does not say what to do once reconnected.")
    }

    /// The server left the prose empty: the reply still lands, and its card says why.
    @MainActor
    func testAReplyWithNoProseIsItsCard() throws {
        let app = try openThread(content: "")
        defer { app.signOut(timeout: UITestTimeout.step) }

        assertCard(in: app, sentences: 1)
        auditScreen("Thread, reconnect card with no prose", in: app)
    }

    /// The prose says why in its own words: the card is the button alone.
    @MainActor
    func testProseThatSaysWhyLeavesTheButtonAlone() throws {
        let app = try openThread(content: "\(Self.why). Ask me again after.")
        defer { app.signOut(timeout: UITestTimeout.step) }

        assertCard(in: app, sentences: 1)
        auditScreen("Thread, reconnect button under its own prose", in: app)
        XCTAssertFalse(app.element(Self.after).exists, "The card repeats what the prose says.")
    }

    /// Asserts the button's label, that `why` is drawn as `sentences` texts, and that no link is written.
    @MainActor
    private func assertCard(in app: XCUIApplication, sentences: Int) {
        let button = app.element(Self.label)
        XCTAssertTrue(button.waitForExistence(timeout: UITestTimeout.step), "No \"\(Self.label)\" under the reply.")
        XCTAssertTrue(button.waitUntilHittable(), "The reconnect button cannot be tapped.")
        XCTAssertFalse(app.element(containing: "Authorize Garmin").exists, "A sign-in is labelled as a grant.")
        XCTAssertFalse(
            app.element(containing: ScriptedPierre.reconnectLink).exists, "The link the button opens is written out.")
        XCTAssertEqual(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", Self.why)).count,
            sentences, "The reply does not say why exactly once")
    }

    /// Signs in to a thread and runs the turn whose reply is `content` with the reconnect block.
    @MainActor
    private func openThread(content: String) throws -> XCUIApplication {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(
            rows: [], turns: [.reconnect(content: content, text: Self.sentence)], issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "The thread never opened.")
        app.composer.tap()
        app.composer.typeText("How was my week?")
        app.buttons["Send"].tap()
        return app
    }
}
