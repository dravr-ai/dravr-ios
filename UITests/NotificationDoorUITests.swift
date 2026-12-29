// ABOUTME: End-to-end test of where Dravr reaches the athlete: Settings, Notifications, this app instead of the chats.
// ABOUTME: The choice reaches the server, the line under it says what it does, and the system is asked for permission.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class NotificationDoorUITests: XCTestCase {
    /// An athlete a chat app reaches starts on both. Choosing this app writes it, says check-ins no
    /// longer go to the chats, and asks the system to allow notifications.
    @MainActor
    func testTheAthleteChoosesToBeToldInThisApp() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.athlete)
        app.openSettingsFromHome()

        let notifications = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notifications'")).firstMatch
        app.scroll(app.topList, to: notifications)
        notifications.tap()
        let thisApp = app.buttons["This app"].firstMatch
        XCTAssertTrue(
            thisApp.waitForExistence(timeout: UITestTimeout.step), "No door is offered: \(app.debugDescription)")
        XCTAssertTrue(app.buttons["Both"].firstMatch.isSelected, "The door in force is not checked.")
        XCTAssertTrue(
            app.element(containing: "the chat you last wrote on").exists, "Nothing says where a check-in goes.")
        auditScreen("Settings, Notifications", in: app)

        thisApp.tap()
        waitUntil("The door never reached the server.") { athlete.door.chosen == "app" }
        NotificationPermission.allow()
        waitFor(thisApp, NSPredicate(format: "isSelected == true"), in: app, "This app is not checked once stored.")
        XCTAssertTrue(
            app.element(containing: "not to your chat apps").waitForExistence(timeout: UITestTimeout.step),
            "The line under the choices does not follow the choice.")
    }
}
