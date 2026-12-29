// ABOUTME: End-to-end test of the own thread's header: it names the agent that leads, a tap asks to change it, a switch shows.
// ABOUTME: The scripted server answers the request with its card, and names another agent once the card's button switched it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ThreadLeadUITests: XCTestCase {
    /// The agent the card switches to: a long name, which the header still draws.
    private static let chosen = "Norwegian Double Threshold Agent"
    /// The card's button, and what a tap on it sends.
    private static let switchButton = CommandButton(label: "Switch to \(chosen)", value: "/agent add @norwegian")
    private static let cardText = "Which agent leads this thread?"
    private static let switchedText = "Your agent has changed."
    /// The message the header sends, and the label its line shows.
    private static let request = "/agent"
    private static let requestLabel = "Change agent"

    /// The header names Dravr and the agent that leads the thread, as one button. A tap sends the
    /// server's change request, which the thread shows as its label, before the answer and after the
    /// server stored it. While that turn runs a tap sends nothing. The card's button switches the
    /// agent, and the header names the new one with the thread still open.
    @MainActor
    func testTheHeaderNamesTheLeadAndFollowsASwitch() throws {
        let hold = Gate()
        let (app, pierre) = try open(turns: [
            .command(Self.cardText, buttons: [Self.switchButton], lead: nil, hold: hold),
            .command(Self.switchedText, buttons: [], lead: Self.chosen, hold: nil),
        ])
        let header = app.navigationBars.buttons[Self.header(ScriptedPierre.agentName)]
        XCTAssertTrue(
            header.waitUntilHittable(timeout: UITestTimeout.launch),
            "The header does not name the agent that leads: \(app.debugDescription)")
        XCTAssertGreaterThanOrEqual(header.frame.height, 44, "The header is under 44 pt.")
        auditScreen("Personal thread, its agent in the header", in: app)

        header.tap()
        XCTAssertTrue(
            app.element(containing: Self.requestLabel).waitForExistence(timeout: UITestTimeout.step),
            "The tap shows no line in the thread: \(app.debugDescription)")
        XCTAssertTrue(app.buttons["Stop this reply"].waitForExistence(timeout: UITestTimeout.step), "No turn runs.")
        XCTAssertFalse(header.isEnabled, "The header takes a tap while a reply is being written.")
        header.tap()
        auditScreen("Personal thread, the change asked for", in: app)
        hold.open()

        let choice = app.buttons[Self.switchButton.label]
        XCTAssertTrue(
            choice.waitForExistence(timeout: UITestTimeout.step), "The card never came: \(app.debugDescription)")
        XCTAssertEqual(pierre.sent, [Self.request], "The header did not send one change request.")
        XCTAssertTrue(app.element(containing: Self.requestLabel).exists, "The line lost its label once stored.")
        XCTAssertFalse(app.element(containing: Self.request).exists, "The thread shows the command it sent.")
        auditScreen("Personal thread, the agent card", in: app)

        choice.tap()
        XCTAssertTrue(
            app.navigationBars.buttons[Self.header(Self.chosen)].waitForExistence(timeout: UITestTimeout.step),
            "The header does not name the agent the thread switched to: \(app.debugDescription)")
        XCTAssertEqual(pierre.sent, [Self.request, Self.switchButton.value])
        XCTAssertTrue(app.element(containing: Self.switchedText).exists, "The thread was left for the switch.")
        auditScreen("Personal thread, a long agent name in the header", in: app)
    }

    /// The header outlives the thread it was opened on: a new topic keeps the name and reads it again,
    /// a turn that moves the person to another thread of theirs names that thread's agent, and a
    /// switch made there shows.
    @MainActor
    func testTheHeaderFollowsATopicAndARotation() throws {
        let (app, pierre) = try open(turns: [
            .topic, .rotate, .command(Self.switchedText, buttons: [], lead: Self.chosen, hold: nil),
        ])
        let header = app.navigationBars.buttons[Self.header(ScriptedPierre.agentName)]
        XCTAssertTrue(header.waitUntilHittable(timeout: UITestTimeout.launch), "The header does not name the agent.")
        let reads = { pierre.requests.count { $0 == "GET /api/chat/personal" } }

        let beforeTopic = reads()
        send("/new", in: app)
        XCTAssertTrue(
            app.element(containing: ScriptedPierre.welcome).waitForExistence(timeout: UITestTimeout.step),
            "The topic never opened: \(app.debugDescription)")
        waitUntil("The lead was not read again after the topic opened.") { reads() > beforeTopic }
        XCTAssertTrue(header.exists, "The header lost its agent with the new topic: \(app.debugDescription)")

        let beforeRotation = reads()
        send("/group create Fresh start", in: app)
        XCTAssertTrue(
            app.element(containing: ScriptedPierre.welcome).waitForNonExistence(timeout: UITestTimeout.step),
            "The app stayed on the thread the turn left: \(app.debugDescription)")
        waitUntil("The new thread's lead was never read.") { reads() > beforeRotation }
        XCTAssertTrue(
            header.waitForExistence(timeout: UITestTimeout.step),
            "The new thread's header does not name its agent: \(app.debugDescription)")

        send(Self.switchButton.value, in: app)
        XCTAssertTrue(
            app.navigationBars.buttons[Self.header(Self.chosen)].waitForExistence(timeout: UITestTimeout.step),
            "The new thread's header does not follow a switch: \(app.debugDescription)")
    }

    /// On a server that names no agent the header is the plain title: Dravr, and no button.
    @MainActor
    func testTheHeaderIsPlainWhileNoAgentIsNamed() throws {
        let (app, pierre) = try open(turns: [], lead: nil)
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "The thread never opened.")
        waitUntil("The app never asked who leads.") { pierre.requests.contains("GET /api/chat/personal") }
        let bar = app.navigationBars.firstMatch
        XCTAssertTrue(
            bar.descendants(matching: .any)[ScriptedPierre.productName].exists, "The header does not name Dravr.")
        XCTAssertFalse(
            bar.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", ScriptedPierre.productName)).firstMatch
                .exists, "A header that names no agent takes a tap: \(app.debugDescription)")
    }

    /// What VoiceOver reads of the header when `agent` leads.
    private static func header(_ agent: String) -> String {
        "\(ScriptedPierre.productName), \(agent)"
    }

    @MainActor
    private func send(_ text: String, in app: XCUIApplication) {
        app.composer.tap()
        app.composer.typeText(text)
        app.buttons["Send"].firstMatch.tap()
    }

    /// Signs in to the athlete's own thread, led by `lead`.
    @MainActor
    private func open(
        turns: [TurnScript], lead: String? = ScriptedPierre.agentName
    ) throws -> (XCUIApplication, ScriptedPierre) {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(
            rows: ScriptedPierre.history(pairs: 1), turns: turns, lead: lead, issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = launchApp(.athlete)
        app.waitForAthleteHome()
        return (app, pierre)
    }
}
