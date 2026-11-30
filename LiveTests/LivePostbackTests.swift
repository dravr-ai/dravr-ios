// ABOUTME: A welcome's button on a real server posts its value back through the send path, and the command it names answers.
// ABOUTME: The live half of the React Native app's slash-command-turn suite: a command turn needs no model, so it runs in every mode.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `coach-home-00@pierre.dev`, in the personal thread a topic opens for them: its welcome offers
/// the agent's first questions as buttons, "What can you see?" among them.
final class LivePostbackTests: XCTestCase {
    /// The welcome button whose postback is a command the server answers itself.
    private static let button = "What can you see?"

    override func setUp() {
        continueAfterFailure = false
    }

    /// "What can you see?" posts its value as the athlete's next message; the server runs the
    /// command it stands for and files the command's reply, which the thread draws with the
    /// command's own buttons.
    func testAWelcomeButtonPostsItsValueAndTheCommandAnswers() async throws {
        let account = try LiveAccount.of(.coached)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let opened = try await server.post("/api/chat/personal/topics", json: [:])
        let thread = try XCTUnwrap(
            ((opened.json as? [String: Any])?["conversation"] as? [String: Any])?["id"] as? String,
            "The server opened no personal thread.")
        let welcome = try await Self.rows(of: thread, on: server).last { $0["role"] as? String == "assistant" }
        let actions = (welcome?["actions"] as? [String: Any])?["actions"] as? [[String: Any]] ?? []
        let value = try XCTUnwrap(
            actions.first { $0["label"] as? String == Self.button }?["value"] as? String,
            "The welcome offers no \"\(Self.button)\" button.")

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            let threads = app.navigationBars["Threads"]
            if threads.waitForExistence(timeout: LiveTiming.step) {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(Self.personalTitle(opened)),"))
                    .firstMatch.tap()
            }
            let buttons = app.buttons.matching(identifier: Self.button)
            XCTAssertTrue(
                buttons.firstMatch.waitForExistence(timeout: LiveTiming.step),
                "The welcome's button is not drawn; the thread shows: \(app.debugDescription)")
            buttons.element(boundBy: buttons.count - 1).tap()
            XCTAssertTrue(
                app.element(containing: "Your Dravr status").waitForExistence(timeout: LiveTiming.step),
                "The command's reply never reached the thread; it shows: \(app.debugDescription)")
            XCTAssertTrue(app.buttons["Finish my profile"].exists, "The command's reply drew none of its buttons.")
            app.endLiveTest()
        }
        let rows = try await Self.rows(of: thread, on: server)
        let asked = try XCTUnwrap(rows.last { $0["role"] as? String == "user" }, "The server holds no message.")
        XCTAssertEqual(asked["finish_reason"] as? String, "command", "The postback was not run as a command.")
        XCTAssertNotEqual(asked["content"] as? String, Self.button, "The button's label was sent in place of \(value).")
    }

    /// The title of the thread `opened` answered, which names its row in the list.
    private static func personalTitle(_ opened: LiveAnswer) -> String {
        ((opened.json as? [String: Any])?["conversation"] as? [String: Any])?["title"] as? String ?? ""
    }

    private static func rows(of thread: String, on server: LiveSession) async throws -> [[String: Any]] {
        let page = try await server.get("/api/chat/conversations/\(thread)/messages")
        return (page.json as? [String: Any])?["messages"] as? [[String: Any]] ?? []
    }
}
