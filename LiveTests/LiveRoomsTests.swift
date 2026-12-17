// ABOUTME: A member of a coached group lands on the list, the room home opened for them beside their personal thread.
// ABOUTME: A row opens its thread and back returns to the list; a coach lands on their pages and a roster row opens a room.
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

    /// A member of a coached group with a personal thread lands on the list, one row for the room
    /// and one for the personal thread, the Today strip under them; a row opens its thread and the
    /// way back returns to the list. The member's room is the app's to open: a member the seed put
    /// in the group holds no room row until home opens it (`POST /api/chat/groups/{id}/room`), so
    /// the room row on the list is the app's doing. What the list leaves out (a coach's thread
    /// about an athlete, an archived thread) is held by `HomeLayoutTests` in DravrChat. The account
    /// is an athlete's: a coach lands on their pages.
    func testTheListHasARowPerRoomAndThePersonalThreadAndARowOpensIt() async throws {
        let account = try LiveAccount.of(.member)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let mine = try await server.get("/api/groups/mine")
        let groups = (mine.json as? [String: Any])?["groups"] as? [[String: Any]] ?? []
        let group = try XCTUnwrap(
            groups.first { $0["role"] as? String == "member" },
            "\(account.email) is a member of no group (HTTP \(mine.status)).")
        let groupID = try XCTUnwrap(group["id"] as? String)
        // The personal thread the list needs beside the room, opened the way the app opens one.
        let opened = try await server.post("/api/chat/personal/topics", json: [:])
        XCTAssertEqual(opened.status, 201, "The server did not open a personal thread (HTTP \(opened.status)).")
        let personal = try XCTUnwrap(
            ((opened.json as? [String: Any])?["conversation"] as? [String: Any])?["title"] as? String,
            "The opened personal thread has no title.")

        // The server names a member's room after its group.
        let title = try XCTUnwrap(group["name"] as? String, "The member's group has no name.")

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            let threads = app.navigationBars["Threads"]
            XCTAssertTrue(
                threads.waitForExistence(timeout: LiveTiming.launch),
                "A member with a room and a personal thread did not land on the list; the app shows: "
                    + app.debugDescription)
            let roomRow = Self.row(titled: title, in: app)
            XCTAssertTrue(
                roomRow.waitForExistence(timeout: LiveTiming.step), "The list has no row for the room \(title).")
            XCTAssertTrue(Self.row(titled: personal, in: app).exists, "The list has no row for \(personal).")
            XCTAssertEqual(
                app.todayStrip.count, 1,
                "The list does not keep the Today strip under its rows.")

            roomRow.tap()
            XCTAssertTrue(app.composer.waitForExistence(timeout: LiveTiming.step), "The room's row opened no thread.")
            XCTAssertFalse(threads.exists, "The list stayed on screen over the thread.")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(
                threads.waitForExistence(timeout: LiveTiming.step), "The way back did not return to the list.")
            XCTAssertTrue(roomRow.waitForExistence(timeout: LiveTiming.step), "The list lost the row it was left from.")
            app.endLiveTest()
        }
        let list = try await server.get("/api/chat/conversations", query: ["limit": "200", "offset": "0"])
        let conversations = (list.json as? [String: Any])?["conversations"] as? [[String: Any]] ?? []
        XCTAssertTrue(
            conversations.contains { $0["group_id"] as? String == groupID && $0["archived_at"] is NSNull },
            "The server holds no room of \(account.email)'s in \(groupID) after home opened.")
    }

    /// An account that coaches lands on Aujourd'hui and Athlètes rather than the list, and the
    /// roster's athlete who shares opens their room with a composer.
    func testACoachLandsOnTheirPagesAndARosterRowOpensTheAthletesRoom() async throws {
        let account = try LiveAccount.of(.rooms)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let roster = try await server.get("/api/coach/roster")
        let athletes = (roster.json as? [String: Any])?["athletes"] as? [[String: Any]] ?? []
        let sharing = athletes.first {
            ($0["status"] as? String).map(WireContractTests.sharingStatuses.contains) ?? false
        }
        let name = try XCTUnwrap(
            sharing?["name"] as? String,
            "\(account.email) coaches no athlete who shares (HTTP \(roster.status)).")

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            let athletesPage = app.navigationBars.buttons["Athletes"].firstMatch
            XCTAssertTrue(
                athletesPage.waitForExistence(timeout: LiveTiming.launch),
                "A coach did not land on their pages; the app shows: \(app.debugDescription)")
            XCTAssertTrue(app.navigationBars.buttons["Me"].firstMatch.exists, "The coach's pages have no Me.")
            XCTAssertFalse(app.navigationBars["Threads"].exists, "A coach landed on the list.")

            athletesPage.tap()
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
            XCTAssertTrue(athletesPage.waitForExistence(timeout: LiveTiming.step), "The way back left the pages.")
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
