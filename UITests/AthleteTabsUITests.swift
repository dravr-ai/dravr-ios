// ABOUTME: End-to-end tests of the athlete's tabs: the app opens on Today, and the Dravr tab counts what is unread.
// ABOUTME: The count goes from the tab while its threads are on screen, and follows the server once one was read.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class AthleteTabsUITests: XCTestCase {
    /// The app opens on Today, not on the threads. The Dravr tab's badge counts the unread messages of
    /// every thread; opening one and leaving the tab takes that one's off the badge.
    @MainActor
    func testTheAppOpensOnTodayAndCountsUnreadMessages() throws {
        let athlete = try serveAthlete(home: .rooms)
        let app = launchApp(.athlete)

        let today = app.athleteTab("Today")
        XCTAssertTrue(today.waitUntilHittable(timeout: UITestTimeout.launch), "No tabs: \(app.debugDescription)")
        XCTAssertTrue(today.isSelected, "The app did not open on Today.")
        XCTAssertTrue(app.navigationBars["Today"].exists, "Today has no title: \(app.debugDescription)")
        let dravr = app.athleteTab("Dravr")
        waitFor(dravr, NSPredicate(format: "value BEGINSWITH '5'"), in: app, "The badge does not count 5 unread.")
        auditScreen("Today, five messages unread", in: app)

        dravr.tap()
        let room = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", ScriptedAthlete.openedRoom))
            .firstMatch
        XCTAssertTrue(room.waitUntilHittable(), "The Dravr tab does not list the threads: \(app.debugDescription)")
        room.tap()
        waitUntil("Opening the room never moved its read marker.") {
            athlete.count("POST /api/chat/conversations/\(ScriptedAthlete.openedRoomID)/read") >= 1
        }

        app.openTab("Plan")
        XCTAssertTrue(
            app.navigationBars["Plan"].waitForExistence(timeout: UITestTimeout.step), "The Plan tab has no title.")
        waitFor(
            dravr, NSPredicate(format: "value BEGINSWITH '2'"), in: app,
            "The badge still counts the room that was read.")
        app.openTab("Dravr")
        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.step), "The tab lost the thread it was left on.")
    }
}
