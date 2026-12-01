// ABOUTME: An athlete with a room and a personal thread on a real server lands on the list, one row each; a coach lands on their tabs.
// ABOUTME: A row opens its thread with a composer and the way back returns to the list; a coach's roster row opens the athlete's room.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `coach-home-01@pierre.dev`, an athlete in a coached squad: its room and their personal thread.
/// `plancoach@pierre.dev`, who coaches a squad: Aujourd'hui and Athlètes, never the list.
final class LiveRoomsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// With a room and a personal thread, home is the list: one row for each, none for a
    /// conversation that is neither, the Today strip under them; a row opens its thread and the
    /// way back returns to the list. The account is an athlete's: a coach lands on their tabs.
    func testTheListHasARowPerRoomAndThePersonalThreadAndARowOpensIt() async throws {
        let account = try LiveAccount.of(.member)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        // The athlete's conversation in their group's room: the seed puts them in the group, and
        // the server opens their room conversation on the first ask.
        let mine = try await server.get("/api/groups/mine")
        let groups = (mine.json as? [String: Any])?["groups"] as? [[String: Any]] ?? []
        let groupID = try XCTUnwrap(
            groups.first { $0["role"] as? String == "member" }?["id"] as? String,
            "\(account.email) is a member of no group (HTTP \(mine.status)).")
        let room = try await server.post("/api/chat/groups/\(groupID)/room", json: [:])
        XCTAssertTrue(
            Self.successStatuses.contains(room.status), "The server did not open the room (HTTP \(room.status)).")
        // The personal thread the list needs beside the room, opened the way the app opens one.
        let opened = try await server.post("/api/chat/personal/topics", json: [:])
        XCTAssertEqual(opened.status, 201, "The server did not open a personal thread (HTTP \(opened.status)).")
        let list = try await server.get("/api/chat/conversations", query: ["limit": "200", "offset": "0"])
        let conversations = (list.json as? [String: Any])?["conversations"] as? [[String: Any]] ?? []
        let isThread: ([String: Any]) -> Bool = { $0["group_id"] is String || $0["personal"] as? Bool == true }
        let listed = conversations.filter(isThread).compactMap { $0["title"] as? String }
        let left = conversations.filter { !isThread($0) }.compactMap { $0["title"] as? String }
        XCTAssertGreaterThan(listed.count, 1, "\(account.email) has \(listed.count) thread(s); the list needs several.")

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
                    "The list shows \(title), which is neither a room nor a personal thread.")
            }
            XCTAssertEqual(
                app.todayStrip.count, 1,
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

    /// An account that coaches lands on Aujourd'hui and Athlètes rather than the list, and the
    /// roster's athlete who shares opens their room with a composer.
    func testACoachLandsOnTheirTabsAndARosterRowOpensTheAthletesRoom() async throws {
        let account = try LiveAccount.of(.rooms)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let roster = try await server.get("/api/coach/roster")
        let athletes = (roster.json as? [String: Any])?["athletes"] as? [[String: Any]] ?? []
        let name = try XCTUnwrap(
            athletes.first { $0["status"] as? String != "no_coach_consent" }?["name"] as? String,
            "\(account.email) coaches no athlete who shares (HTTP \(roster.status)).")

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            let athletesTab = app.tabBars.buttons["Athletes"]
            XCTAssertTrue(
                athletesTab.waitForExistence(timeout: LiveTiming.launch),
                "A coach did not land on their tabs; the app shows: \(app.debugDescription)")
            XCTAssertTrue(app.tabBars.buttons["Today"].exists, "The coach's tabs have no Today.")
            XCTAssertFalse(app.navigationBars["Threads"].exists, "A coach landed on the list.")

            athletesTab.tap()
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: LiveTiming.step), "\(name) is not on the roster.")
            row.tap()
            let field = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "elementType == %d OR elementType == %d", XCUIElement.ElementType.textField.rawValue,
                    XCUIElement.ElementType.textView.rawValue)
            ).firstMatch
            XCTAssertTrue(
                field.waitForExistence(timeout: LiveTiming.step),
                "\(name)'s room opened no composer: \(app.debugDescription)")
            app.navigationBars.buttons["BackButton"].tap()
            XCTAssertTrue(athletesTab.waitForExistence(timeout: LiveTiming.step), "The way back left the tabs.")
            app.endLiveTest()
        }
    }

    /// The list's row for the thread titled `title`: its name alone when it has no message yet,
    /// else its name, then what it says and when.
    @MainActor
    private static func row(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title), ")).firstMatch
    }

    /// The statuses of a room the server opened now (201) or already held (200).
    private static let successStatuses: Set<Int> = [200, 201]
}
