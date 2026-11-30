// ABOUTME: A person with a room and a personal thread on a real server lands on the list: one row for each.
// ABOUTME: A row opens its thread with a composer, and the way back returns to the same list (chat/05 and chat/07 of the React Native app).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `plancoach@pierre.dev`: the group room of the squad they coach, and their thread about one
/// athlete of it.
final class LiveRoomsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// With a room and a personal thread, home is the list: one row for each, none for the
    /// coach's thread about an athlete (the coach's side of the app lists athletes, not threads),
    /// the Today strip under them; a row opens its thread and the way back returns to the list.
    func testTheListHasARowPerRoomAndThePersonalThreadAndARowOpensIt() async throws {
        let account = try LiveAccount.of(.rooms)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        // The personal thread the list needs beside the room, opened the way the app opens one.
        let opened = try await server.post("/api/chat/personal/topics", json: [:])
        XCTAssertEqual(opened.status, 201, "The server did not open a personal thread (HTTP \(opened.status)).")
        let list = try await server.get("/api/chat/conversations", query: ["limit": "200", "offset": "0"])
        let conversations = (list.json as? [String: Any])?["conversations"] as? [[String: Any]] ?? []
        let isThread: ([String: Any]) -> Bool = { $0["group_id"] is String || $0["personal"] as? Bool == true }
        let listed = conversations.filter(isThread).compactMap { $0["title"] as? String }
        let left = conversations.filter { !isThread($0) }.compactMap { $0["title"] as? String }
        XCTAssertGreaterThan(listed.count, 1, "\(account.email) has \(listed.count) thread(s); the list needs several.")
        XCTAssertFalse(left.isEmpty, "\(account.email) has no thread about an athlete for the list to leave out.")

        try await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            let threads = app.navigationBars["Threads"]
            XCTAssertTrue(
                threads.waitForExistence(timeout: LiveTiming.launch),
                "Several threads did not land on the list; the app shows: \(app.debugDescription)")
            let rows = listed.map { Self.row(titled: $0, in: app) }
            for (title, row) in zip(listed, rows) {
                XCTAssertTrue(row.waitForExistence(timeout: LiveTiming.step), "The list has no row for \(title).")
            }
            for title in left {
                XCTAssertFalse(
                    Self.row(titled: title, in: app).exists,
                    "The list shows the coach's thread about \(title).")
            }
            XCTAssertEqual(
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).count, 1,
                "The list does not keep the Today strip under its rows.")

            let first = try XCTUnwrap(rows.first)
            first.tap()
            XCTAssertTrue(app.composer.waitForExistence(timeout: LiveTiming.step), "The row opened no thread.")
            XCTAssertFalse(threads.exists, "The list stayed on screen over the thread.")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(
                threads.waitForExistence(timeout: LiveTiming.step), "The way back did not return to the list.")
            XCTAssertTrue(first.waitForExistence(timeout: LiveTiming.step), "The list lost the row it was left from.")
            app.endLiveTest()
        }
    }

    /// The list's row for the thread titled `title`: its name alone when it has no message yet,
    /// else its name, then what it says and when.
    @MainActor
    private static func row(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title), ")).firstMatch
    }
}
