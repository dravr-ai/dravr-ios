// ABOUTME: End-to-end tests of the check-in: the form sent from the sheet, its card changed in place, an answer queued offline.
// ABOUTME: Also the hour the athlete chooses in Settings; each wait is on the screen or on the scripted server's log.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CheckInUITests: XCTestCase {
    /// The line under an answer the server does not have yet.
    private static let queuedLine = "Not sent yet · it will go on its own as soon as you're back online"

    /// Signs the scripted athlete in and waits for home, which is their one thread.
    @MainActor
    private func launchIntoHome() -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launch()
        signInOnce(app)
        return app
    }

    /// Signs in when the launch lands on sign-in; a session kept from before lands on home.
    @MainActor
    private func signInOnce(_ app: XCUIApplication) {
        if app.buttons["Sign in"].waitForExistence(timeout: 5) {
            app.signInThroughHostedPage()
        }
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Home never opened.")
    }

    /// Opens the check-in the way a notification's own tap does: through the app's link.
    @MainActor
    private func openCheckIn(_ app: XCUIApplication) {
        XCUIDevice.shared.system.open(URL(string: "dravr://check-in")!)
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The check-in sheet never opened: \(app.debugDescription)")
    }

    /// The button that sends the sheet, once the coach's name has arrived beside the agent's.
    @MainActor
    private func sendButton(_ app: XCUIApplication) -> XCUIElement {
        let send = app.buttons["Send to \(ScriptedAthlete.coachName) and \(ScriptedAthlete.personalTitle)"]
        XCTAssertTrue(
            send.waitForExistence(timeout: UITestTimeout.step), "The sheet offers no send: \(app.debugDescription)")
        return send
    }

    /// The form states last night as a fact and asks nothing a source measured; pain starts empty so
    /// the form cannot be sent until the athlete picks one. Sent, it posts its card, which says it can
    /// be changed, and changing it changes the one answer of the day.
    @MainActor
    func testTheFormIsSentThenChangedFromItsCard() throws {
        let athlete = try serveAthlete()
        let app = launchIntoHome()
        defer { app.signOut(timeout: UITestTimeout.step) }

        openCheckIn(app)
        XCTAssertTrue(
            app.element(containing: "already read from Garmin Forerunner 965").waitForExistence(
                timeout: UITestTimeout.step),
            "Last night is not stated as a fact.")
        auditScreen("Check-in sheet", in: app)
        XCTAssertFalse(app.element(containing: "Sleep").exists, "The form asks about sleep, which a source measured.")
        let send = sendButton(app)
        waitFor(
            send, NSPredicate(format: "enabled == false"), in: app, "The form can be sent before the pain is picked.")
        app.buttons["Strong"].tap()
        waitFor(send, NSPredicate(format: "enabled == true"), in: app, "Picking the pain did not enable the form.")
        auditScreen("Check-in sheet, pain picked", in: app)
        send.tap()

        waitUntil("The form never reached the server.") { athlete.checkIn.answers.count == 1 }
        XCTAssertTrue(athlete.checkIn.answers[0].contains("\"pain\":\"strong\""), athlete.checkIn.answers[0])
        XCTAssertTrue(app.navigationBars["Check-in"].waitForNonExistence(timeout: UITestTimeout.step))
        let card = app.element(containing: "Pain: strong")
        XCTAssertTrue(card.waitForExistence(timeout: UITestTimeout.step), "The answer's card never reached the thread.")
        auditScreen("Thread, check-in card", in: app)

        let edit = app.buttons["Edit your check-in answer"]
        XCTAssertTrue(edit.waitForExistence(timeout: UITestTimeout.step), "The card offers no way to change it.")
        edit.tap()
        XCTAssertTrue(app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step))
        app.buttons["Light"].tap()
        sendButton(app).tap()
        waitUntil("The change never reached the server.") { athlete.checkIn.answers.count == 2 }
        XCTAssertTrue(
            app.element(containing: "Pain: light").waitForExistence(timeout: UITestTimeout.step),
            "The card did not change in place.")
        XCTAssertEqual(athlete.count("PUT /api/me/check-in/answers/\(ScriptedCheckIn.answerID)"), 1)
    }

    /// An answer given with no network is kept, says it has not been sent and that it will go by
    /// itself, survives the app being closed, and goes when the network is back.
    @MainActor
    func testAnAnswerGivenOfflineWaitsAcrossARelaunchAndGoesByItself() throws {
        let athlete = try serveAthlete()
        athlete.checkIn.setOffline(true)
        let app = launchIntoHome()
        defer { app.signOut(timeout: UITestTimeout.step) }

        openCheckIn(app)
        app.buttons["None"].tap()
        sendButton(app).tap()
        XCTAssertTrue(
            app.element(containing: Self.queuedLine).waitForExistence(timeout: UITestTimeout.step),
            "The answer says nothing of being queued: \(app.debugDescription)")
        auditScreen("Thread, check-in answer waiting to send", in: app)
        XCTAssertTrue(athlete.checkIn.answers.isEmpty, "The offline server saw the answer.")

        app.terminate()
        app.launch()
        signInOnce(app)
        XCTAssertTrue(
            app.element(containing: Self.queuedLine).waitForExistence(timeout: UITestTimeout.step),
            "The queued answer did not survive the relaunch.")

        athlete.checkIn.setOffline(false)
        app.leaveAndReturn()
        waitUntil("The queued answer never went once the network was back.") { athlete.checkIn.answers.count == 1 }
        XCTAssertTrue(
            app.element(containing: Self.queuedLine).waitForNonExistence(timeout: UITestTimeout.step),
            "The queued line stayed after the answer was sent.")
        XCTAssertTrue(app.element(containing: "Pain: none").waitForExistence(timeout: UITestTimeout.step))
    }

    /// At the largest text size the send button is not pinned over the answers, where it wrapped to
    /// four lines and hid a third of the sheet: it ends the form, so every answer can be scrolled
    /// clear and tapped, and the send is reached by scrolling. The answer waiting to be sent is drawn
    /// in full: as tall as the same answer's card once the server has it, which a bubble cut to one
    /// line, losing the pain, is not.
    @MainActor
    func testTheWaitingAnswerIsDrawnInFullAtTheLargestTextSize() throws {
        let athlete = try serveAthlete()
        athlete.checkIn.setOffline(true)
        let app = XCUIApplication.english()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        signInOnce(app)
        defer { app.signOut(timeout: UITestTimeout.step) }

        openCheckIn(app)
        auditScreen("Check-in sheet, largest text size", in: app)
        let strong = app.buttons["Strong"]
        let send = sendButton(app)
        XCTAssertFalse(send.isHittable, "The send is pinned over the top of the form at the largest text size.")
        let form = app.scrollViews.firstMatch
        app.scroll(form, to: strong)
        XCTAssertTrue(strong.isHittable, "The last pain answer cannot be scrolled clear: \(app.debugDescription)")
        strong.tap()
        waitFor(strong, NSPredicate(format: "selected == true"), in: app, "The tap did not pick strong pain.")
        app.scroll(form, to: send)
        XCTAssertTrue(send.waitUntilHittable(), "The send at the end of the form cannot be reached.")
        waitFor(send, NSPredicate(format: "enabled == true"), in: app, "Picking the pain did not enable the send.")
        auditScreen("Check-in sheet, send at the end, largest text size", in: app)
        send.tap()
        let waiting = app.element(containing: Self.queuedLine)
        XCTAssertTrue(waiting.waitForExistence(timeout: UITestTimeout.step), "The answer is not shown as waiting.")
        auditScreen("Thread, waiting check-in answer at the largest text size", in: app)
        waitFor(
            waiting, NSPredicate(format: "label CONTAINS 'Pain: strong'"), in: app,
            "The waiting answer does not say the pain.")
        let waitingHeight = waiting.frame.height

        athlete.checkIn.setOffline(false)
        app.leaveAndReturn()
        let card = app.element(containing: "Pain: strong")
        XCTAssertTrue(
            app.element(containing: Self.queuedLine).waitForNonExistence(timeout: UITestTimeout.step),
            "The waiting line stayed after the answer was sent.")
        XCTAssertTrue(card.waitForExistence(timeout: UITestTimeout.step), "The card never reached the thread.")
        auditScreen("Thread, check-in card at the largest text size", in: app)
        XCTAssertGreaterThanOrEqual(
            waitingHeight, card.frame.height, "The waiting answer is shorter than its card: it is cut.")
    }

    /// Turning a check-in on asks the system for notifications; the hour it goes out from is the
    /// athlete's to choose and is written beside the cadence.
    @MainActor
    func testTheHourOfTheCheckInIsChosenInSettings() throws {
        let athlete = try serveAthlete()
        let app = launchIntoHome()
        defer {
            app.closeSheet(timeout: UITestTimeout.step)
            app.signOut(timeout: UITestTimeout.step)
        }

        app.buttons["Profile and settings"].tap()
        let checkIns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check-ins'")).firstMatch
        XCTAssertTrue(checkIns.waitForExistence(timeout: UITestTimeout.step), "Settings list no check-ins.")
        checkIns.tap()
        let daily = app.buttons["Every morning"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: UITestTimeout.step), "The cadences are not offered.")
        auditScreen("Settings, Check-ins", in: app)
        daily.tap()
        waitUntil("The cadence never reached the server.") { athlete.checkIn.routine?.cadence == "daily" }
        NotificationPermission.allow()

        let hour = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Time'")).firstMatch
        XCTAssertTrue(hour.waitForExistence(timeout: UITestTimeout.step), "No hour is offered: \(app.debugDescription)")
        auditScreen("Settings, Check-ins with a daily cadence", in: app)
        hour.tap()
        let seven = app.buttons.matching(NSPredicate(format: "label CONTAINS '7:00'")).firstMatch
        XCTAssertTrue(seven.waitForExistence(timeout: UITestTimeout.step), "7:00 is not offered.")
        auditScreen("Settings, check-in hour choices", in: app)
        seven.tap()
        waitUntil("The hour never reached the server.") { athlete.checkIn.routine?.hour == 7 }
    }
}
