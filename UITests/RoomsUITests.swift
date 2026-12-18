// ABOUTME: End-to-end tests of home's rooms list: the server's order, unread counts, search, a group room and its read marker.
// ABOUTME: Also a home that could not be read, and a refresh that fails offline or on the server, each with its Retry.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class RoomsUITests: XCTestCase {
    /// Several threads are listed in the server's order, newest first, each badged with what is
    /// unread. The athlete's own thread is Dravr's, and its last words, the agent's, are not
    /// prefixed with a name again. Search narrows the list, finds the own thread by Dravr's name,
    /// and says when nothing matches. A group room opens on its members' words under their names
    /// and the coach's correction under its heading; reading it moves the marker, and back on the
    /// list its badge is gone.
    @MainActor
    func testRoomsListOpensARoomAndClearsItsUnread() throws {
        let athlete = try serveAthlete(home: .rooms)
        let app = launchSignedIn(athlete)

        let personal = row(app, ScriptedAthlete.personalTitle)
        let opened = row(app, ScriptedAthlete.openedRoom)
        let other = row(app, ScriptedAthlete.otherRoom)
        XCTAssertTrue(
            opened.waitForExistence(timeout: UITestTimeout.step), "The room is not listed: \(app.debugDescription)")
        auditScreen("Threads list", in: app)
        XCTAssertTrue(personal.exists && other.exists, "A thread is missing from the list: \(app.debugDescription)")
        XCTAssertLessThan(personal.frame.minY, opened.frame.minY, "The newest thread is not listed first.")
        XCTAssertLessThan(opened.frame.minY, other.frame.minY, "The oldest thread is not listed last.")
        waitFor(
            personal, NSPredicate(format: "label CONTAINS '2 unread'"), in: app,
            "The personal thread's unread count is missing.")
        waitFor(
            opened, NSPredicate(format: "label CONTAINS '3 unread'"), in: app, "The room's unread count is missing.")
        waitFor(
            opened, NSPredicate(format: "label CONTAINS %@", ScriptedAthlete.correction), in: app,
            "The room's row does not preview its last message.")
        waitFor(other, NSPredicate(format: "NOT (label CONTAINS 'unread')"), in: app, "A read room is badged.")
        assertOwnThreadRow(personal, in: app)

        narrowBySearch(app, matching: opened, notMatching: personal)

        opened.tap()
        XCTAssertTrue(
            app.element(containing: "Félix Morin").waitForExistence(timeout: UITestTimeout.step),
            "A member's words are not shown under their name: \(app.debugDescription)")
        auditScreen("Group room", in: app)
        XCTAssertTrue(app.element(containing: "Laurence Caron").exists, "Another member's name is missing.")
        XCTAssertTrue(
            app.element("Correction from Coach Home, your human coach").exists,
            "The coach's correction of the athlete's own reply carries no heading: \(app.debugDescription)")
        XCTAssertTrue(app.element(containing: ScriptedAthlete.correction).exists, "The correction's words are missing.")
        waitUntil("Opening the room never moved its read marker.") {
            athlete.count("POST /api/chat/conversations/\(ScriptedAthlete.openedRoomID)/read") >= 1
        }

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let reread = row(app, ScriptedAthlete.openedRoom)
        XCTAssertTrue(reread.waitForExistence(timeout: UITestTimeout.step), "Back did not return to the list.")
        waitFor(
            reread, NSPredicate(format: "NOT (label CONTAINS 'unread')"), in: app,
            "The room read on screen is still badged unread; requests: \(athlete.requests.suffix(12))")
        waitFor(
            row(app, ScriptedAthlete.personalTitle), NSPredicate(format: "label CONTAINS '2 unread'"), in: app,
            "An unopened thread lost its badge.")
        XCTAssertFalse(
            app.element(containing: "You're offline.").exists, "Coming back from the room reports a failed read.")
    }

    /// A member of a coached group whose list holds no row for it has their room opened on the
    /// first read of home, once, and the list read again holds it: home is then the list, the
    /// room beside the personal thread, and a refresh opens nothing more.
    @MainActor
    func testAMembersRoomTheListLacksIsOpenedAndListed() throws {
        let athlete = try serveAthlete(home: .unfiledRoom)
        let app = launchSignedIn(athlete)

        let room = row(app, ScriptedAthlete.coachedGroupName)
        XCTAssertTrue(
            room.waitForExistence(timeout: UITestTimeout.step),
            "The member's room is not listed: \(app.debugDescription)")
        XCTAssertTrue(row(app, ScriptedAthlete.personalTitle).exists, "The personal thread left the list.")
        let opening = "POST /api/chat/groups/\(ScriptedAthlete.coachedGroupID)/room"
        XCTAssertEqual(athlete.count(opening), 1, "The room was not opened exactly once: \(athlete.requests)")
        let reads = athlete.requests.filter { $0 == "GET /api/chat/conversations" || $0 == opening }
        XCTAssertEqual(
            Array(reads.prefix(3)), ["GET /api/chat/conversations", opening, "GET /api/chat/conversations"],
            "Home did not read the list again after opening the room: \(reads)")

        pullToRefresh(app)
        XCTAssertTrue(room.waitForExistence(timeout: UITestTimeout.step), "A refresh lost the room.")
        XCTAssertEqual(athlete.count(opening), 1, "A refresh opened the room a second time.")
    }

    /// A home the server could not answer says so with Retry, which reads it again. Once listed, a
    /// refresh that reaches no server and one the server refuses each show the bar over the rows
    /// that were read, worded for its cause, and Retry takes the bar away once the server answers.
    @MainActor
    func testFailedReadsOfferRetryAndRecover() throws {
        let athlete = try serveAthlete(home: .unavailable)
        let app = launchApp(.athlete)

        XCTAssertTrue(
            app.element("Your threads couldn't be loaded.").waitForExistence(timeout: UITestTimeout.launch),
            "A home the server could not answer does not say so: \(app.debugDescription)")
        auditScreen("Threads list, failed to load", in: app)
        athlete.setHome(.rooms)
        app.buttons["Retry"].firstMatch.tap()
        let opened = row(app, ScriptedAthlete.openedRoom)
        XCTAssertTrue(opened.waitForExistence(timeout: UITestTimeout.step), "Retry did not read home again.")

        athlete.setHome(.offline)
        pullToRefresh(app)
        let offline = app.element(containing: "You're offline.")
        XCTAssertTrue(
            offline.waitForExistence(timeout: UITestTimeout.step),
            "A refresh that reached no server shows no bar: \(app.debugDescription)")
        auditScreen("Threads list, offline bar", in: app)
        XCTAssertTrue(opened.exists, "The rows read before were dropped when a refresh failed.")
        let retry = app.buttons["Retry"].firstMatch
        XCTAssertTrue(retry.waitUntilHittable(), "The bar's Retry cannot be tapped.")

        athlete.setHome(.unavailable)
        retry.tap()
        XCTAssertTrue(
            app.element(containing: "Dravr is temporarily unavailable.").waitForExistence(timeout: UITestTimeout.step),
            "A refresh the server refused is worded as being offline: \(app.debugDescription)")
        auditScreen("Threads list, server unavailable bar", in: app)
        XCTAssertFalse(offline.exists, "The bar kept the offline wording after the server answered.")

        athlete.setHome(.rooms)
        app.buttons["Retry"].firstMatch.tap()
        XCTAssertTrue(
            app.element(containing: "Dravr is temporarily unavailable.").waitForNonExistence(
                timeout: UITestTimeout.step),
            "The bar stayed after the server answered.")
        XCTAssertFalse(app.buttons["Retry"].exists, "Retry stayed after the server answered.")
        XCTAssertTrue(opened.exists, "The rows are gone after the recovery.")
    }

    // MARK: - Steps

    /// Launches the app and signs in, then waits for home's list.
    @MainActor
    private func launchSignedIn(_ athlete: ScriptedAthlete) -> XCUIApplication {
        let app = launchApp(.athlete)
        XCTAssertTrue(
            app.navigationBars["Threads"].waitForExistence(timeout: UITestTimeout.launch),
            "Home did not list the threads: \(app.debugDescription)")
        return app
    }

    /// The list's row of the thread named `name`.
    @MainActor
    private func row(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// The athlete's own thread is listed as Dravr's, and its agent's last words stand alone: the
    /// row's name already says who wrote them, and the specialist's title is not shown.
    @MainActor
    private func assertOwnThreadRow(_ personal: XCUIElement, in app: XCUIApplication) {
        waitFor(
            personal, NSPredicate(format: "label CONTAINS %@", ", Available commands"), in: app,
            "The own thread's row names its agent again before the agent's words: \(personal.label)")
        XCTAssertFalse(
            personal.label.contains("Ultra-Trail Agent"), "The own thread's row shows the specialist's title.")
    }

    /// Search keeps the room it names and drops the other thread, finds the athlete's own thread
    /// by the name it is listed under, says when nothing matches, and gives the whole list back
    /// once it is closed.
    @MainActor
    private func narrowBySearch(_ app: XCUIApplication, matching opened: XCUIElement, notMatching personal: XCUIElement)
    {
        search(app, for: "Gran Fondo")
        XCTAssertTrue(opened.waitUntilHittable(), "The matching room left the list.")
        XCTAssertTrue(
            personal.waitForNonExistence(timeout: UITestTimeout.step), "Search kept a thread that does not match.")
        auditScreen("Threads list, search results", in: app)
        search(app, for: ScriptedAthlete.personalTitle)
        XCTAssertTrue(personal.waitUntilHittable(), "Searching for Dravr does not find the athlete's own thread.")
        XCTAssertTrue(
            opened.waitForNonExistence(timeout: UITestTimeout.step), "Searching for Dravr kept a room.")
        search(app, for: "zzz")
        XCTAssertTrue(
            app.element("No threads match “zzz”.").waitForExistence(timeout: UITestTimeout.step),
            "A search with no match does not say so.")
        auditScreen("Threads list, search with no match", in: app)
        app.buttons["close"].firstMatch.tap()
        XCTAssertTrue(
            personal.waitForExistence(timeout: UITestTimeout.step), "Ending the search did not restore the list.")
    }

    /// Types `text` into the list's search field, opening it first.
    @MainActor
    private func search(_ app: XCUIApplication, for text: String) {
        let field = app.searchFields.firstMatch
        if !field.exists {
            app.buttons["Search"].firstMatch.tap()
        }
        XCTAssertTrue(field.waitForExistence(timeout: UITestTimeout.step), "The list offers no search field.")
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != "Search" {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
    }

    /// Pulls the list down from its first row, as a person refreshing it does.
    @MainActor
    private func pullToRefresh(_ app: XCUIApplication) {
        let top = app.cells.firstMatch.exists ? app.cells.firstMatch : app.buttons.firstMatch
        let start = top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 400)))
    }
}
