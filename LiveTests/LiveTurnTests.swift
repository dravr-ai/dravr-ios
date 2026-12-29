// ABOUTME: Turns on a real server: with a model, a reply streams under a step label and a plan question draws the plan card.
// ABOUTME: With none, the question stays once and the server's own reply for the failed turn is shown (the turn-* suites).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// Sending from the composer, shared by both classes.
extension XCUIApplication {
    /// Types `text` into the composer and sends it: Send is disabled while the composer is empty
    /// and enabled once it holds the message (the React Native app's chat/02 and chat/03).
    @MainActor
    func send(_ text: String) {
        let field = composer
        XCTAssertTrue(field.waitForExistence(timeout: LiveTiming.launch), "The thread has no composer.")
        let sendButton = buttons["Send"]
        XCTAssertFalse(sendButton.isEnabled, "Send is enabled on an empty composer.")
        field.tap()
        field.typeText(text)
        XCTAssertTrue(sendButton.isEnabled, "Send stays disabled with a message typed.")
        sendButton.tap()
    }

    /// The reader's own bubbles that carry `text`.
    @MainActor
    func ownMessages(_ text: String) -> XCUIElementQuery {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "You, \(text)"))
    }
}

/// Run by live.sh when the stack has a model chain (`PIERRE_LLM_CHAIN` set): each turn costs one
/// model call, so these are the only tests that need a key.
final class LiveTurnTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A question about the athlete's plan streams its answer under a step label (the turn trail),
    /// ends with Send back in the composer, and draws the plan card from the reply's blocks: the
    /// live half of turn-progress and turn-envelope-blocks.
    @MainActor
    func testAPlanQuestionStreamsUnderAStepLabelAndDrawsThePlanCard() throws {
        XCTAssertTrue(LiveAccount.stackRunsAModel, "live.sh runs this class only on a stack with a model.")
        let account = try LiveAccount.of(.athlete)
        let app = XCUIApplication.live()
        app.launchSignedOut()
        app.signIn(as: account)
        app.openTab("Dravr")

        app.send("Show me my training plan as a plan card.")
        let stop = app.buttons["Stop this reply"]
        XCTAssertTrue(stop.waitForExistence(timeout: LiveTiming.step), "Send did not become Stop while the turn ran.")
        // A running reply is the agent's row with no time yet: after the agent's name, its line is
        // the step it is on ("Dravr, Thinking"), where a finished one has a time.
        let step = app.agentRows(matching: "[^0-9].*").firstMatch
        XCTAssertTrue(
            step.waitForExistence(timeout: LiveTiming.step),
            "No step label showed while the turn ran; the thread shows: \(app.debugDescription)")
        XCTAssertTrue(stop.waitForNonExistence(timeout: LiveTiming.turn), "The turn never ended.")
        XCTAssertTrue(app.buttons["Send"].waitForExistence(timeout: LiveTiming.step), "Send did not come back.")
        XCTAssertFalse(app.buttons["Retry"].exists, "The plan turn failed: \(app.debugDescription)")
        let latest = app.buttons["Latest messages"]
        if latest.exists {
            latest.tap()
        }
        XCTAssertTrue(
            app.element(containing: "Goal race").waitForExistence(timeout: LiveTiming.step),
            "The reply drew no plan card naming the season's goal race; the thread shows: \(app.debugDescription)")
        app.endLiveTest()
    }
}

/// Run by live.sh when the stack has a model chain, as ``LiveTurnTests`` is.
final class LiveTurnRestoreTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The app closed while a turn runs finds it still running when it opens again: the thread
    /// says the agent is replying, and the reply the server wrote lands in place of that line. The
    /// live half of turn-progress's restored turn.
    func testATurnStillRunningAfterARelaunchIsAwaitedUntilItsReplyLands() async throws {
        XCTAssertTrue(LiveAccount.stackRunsAModel, "live.sh runs this class only on a stack with a model.")
        let account = try LiveAccount.of(.coached)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let question = "Look at my last four weeks of training and tell me how my load moved, week by week."
        try await LiveFailedTurnTests.ensurePersonalThread(on: server)

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.openFromList(ScriptedPierre.productName)
            app.send(question)
            XCTAssertTrue(
                app.buttons["Stop this reply"].waitForExistence(timeout: LiveTiming.step), "The turn never started.")
        }
        // Stop shows as the app starts sending, before the server holds the question: closing the
        // app then can lose the question itself, so the app closes only once the server keeps it.
        try await LiveFailedTurnTests.awaitQuestion(question, on: server)

        await MainActor.run {
            let app = XCUIApplication.live()
            app.terminate()
            app.launch()
            app.openFromList(ScriptedPierre.productName)
            let awaiting = app.element(containing: "is replying")
            XCTAssertTrue(
                awaiting.waitForExistence(timeout: LiveTiming.launch),
                "The reopened thread does not say the agent is still replying; it shows: \(app.debugDescription)")
            XCTAssertTrue(awaiting.waitForNonExistence(timeout: LiveTiming.turn), "The awaited reply never landed.")
        }
        let rows = try await LiveFailedTurnTests.rows(of: server)
        let asked = try XCTUnwrap(
            rows.lastIndex { $0["role"] as? String == "user" && $0["content"] as? String == question },
            "The server did not keep the question.")
        let reply = try XCTUnwrap(
            rows[(asked + 1)...].first { $0["role"] as? String == "assistant" }?["content"] as? String,
            "The server holds no reply to the question.")

        await MainActor.run {
            let app = XCUIApplication.live()
            XCTAssertEqual(app.ownMessages(question).count, 1, "The question is not in the thread exactly once.")
            let opening = LiveFailedTurnTests.opening(of: reply)
            XCTAssertTrue(
                app.element(containing: opening).waitForExistence(timeout: LiveTiming.step),
                "The thread does not show the reply the server wrote (\(opening)…): \(app.debugDescription)")
            app.endLiveTest()
        }
    }
}

/// Run by live.sh when the stack has no model (`PIERRE_LLM_CHAIN` unset): the stack's chain is a
/// local endpoint nothing listens on, so the server streams its `failed` frame for every turn, and
/// files the question with its own apology as the reply.
final class LiveFailedTurnTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A turn no model answers keeps the question in the thread once and shows the reply the
    /// server filed for it; the server holds the question, so no retry offers to send it twice.
    /// The live half of the React Native app's turn-failure suite, against today's server.
    func testATurnNoModelAnswersKeepsTheQuestionAndShowsTheServersReply() async throws {
        XCTAssertFalse(LiveAccount.stackRunsAModel, "live.sh runs this class only on a stack with no model.")
        let account = try LiveAccount.of(.coached)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let question = "How did my week go? \(UUID().uuidString.prefix(8))"
        try await Self.ensurePersonalThread(on: server)

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.openFromList(ScriptedPierre.productName)
            app.send(question)
            XCTAssertTrue(
                app.buttons["Send"].waitForExistence(timeout: LiveTiming.step)
                    && !app.buttons["Stop this reply"].exists,
                "The turn never ended; the thread shows: \(app.debugDescription)")
        }
        let rows = try await Self.rows(of: server)
        let asked = try XCTUnwrap(
            rows.lastIndex { $0["role"] as? String == "user" && $0["content"] as? String == question },
            "The server did not keep the question.")
        let reply = try XCTUnwrap(
            rows[(asked + 1)...].first { $0["role"] as? String == "assistant" }?["content"] as? String,
            "The server filed no reply for the failed turn.")

        await MainActor.run {
            let app = XCUIApplication.live()
            let opening = Self.opening(of: reply)
            XCTAssertTrue(
                app.element(containing: opening).waitForExistence(timeout: LiveTiming.step),
                "The thread does not show the reply the server filed (\(opening)…): \(app.debugDescription)")
            XCTAssertEqual(app.ownMessages(question).count, 1, "The question is not kept in the thread exactly once.")
            XCTAssertFalse(
                app.buttons["Retry"].exists, "A question the server holds is offered for a second send.")
            app.endLiveTest()
        }
    }

    /// The characters of the server's reply looked for on screen: enough to be its own.
    static let replyOpening = 30

    /// The first words of a reply as the thread reads them out: its first line of text, without
    /// the Markdown marks the thread draws as styling, cut to ``replyOpening`` characters.
    static func opening(of reply: String) -> String {
        let marks = CharacterSet(charactersIn: "*_#>`")
        let line =
            reply.split(separator: "\n").lazy
            .map { String($0.unicodeScalars.filter { !marks.contains($0) }) }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        let words = line.hasPrefix("- ") ? String(line.dropFirst(2)) : line
        return String(words.prefix(replyOpening))
    }

    /// Makes sure the athlete has the personal thread a coached member opens from the list: the one
    /// the server resolves, else one a topic opens now, as home opens one. Its row goes by
    /// `ScriptedPierre.productName`, whatever title the server gives it after its agent.
    static func ensurePersonalThread(on server: LiveSession) async throws {
        let personal = try await server.get("/api/chat/personal")
        if (personal.json as? [String: Any])?["conversation"] is [String: Any] {
            return
        }
        let opened = try await server.post("/api/chat/personal/topics", json: [:])
        guard (opened.json as? [String: Any])?["conversation"] is [String: Any] else {
            throw LiveSuiteError.request("the server opened no personal thread (HTTP \(opened.status))")
        }
    }

    /// Waits until the caller's personal thread on the server holds `question` as one of its own
    /// messages, reading it again each second for up to ``LiveTiming/step``.
    ///
    /// - Throws: ``LiveSuiteError/request(_:)`` when the server still lacks it at the end.
    static func awaitQuestion(_ question: String, on server: LiveSession) async throws {
        let deadline = Date().addingTimeInterval(LiveTiming.step)
        while Date() < deadline {
            let held = try await rows(of: server).contains {
                $0["role"] as? String == "user" && $0["content"] as? String == question
            }
            if held {
                return
            }
            try await Task.sleep(for: .seconds(1))
        }
        throw LiveSuiteError.request("the server never held the question the app sent")
    }

    /// The caller's personal thread's rows, oldest first.
    static func rows(of server: LiveSession) async throws -> [[String: Any]] {
        let personal = try await server.get("/api/chat/personal")
        let conversation = (personal.json as? [String: Any])?["conversation"] as? [String: Any]
        guard let id = conversation?["id"] as? String else {
            throw LiveSuiteError.request("the athlete has no personal thread")
        }
        let page = try await server.get("/api/chat/conversations/\(id)/messages")
        return (page.json as? [String: Any])?["messages"] as? [[String: Any]] ?? []
    }
}
