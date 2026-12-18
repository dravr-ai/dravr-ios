// ABOUTME: End-to-end tests of the check-in: the form sent from the sheet, its card changed in place, an answer queued offline.
// ABOUTME: Also the hour the athlete chooses in Settings; each wait is on the screen or on the scripted server's log.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CheckInUITests: XCTestCase {
    /// The line under an answer the server does not have yet.
    private static let queuedLine = "Not sent yet · it will go on its own as soon as you're back online"
    /// What that line adds when the answer tells the human coach once it goes.
    private static let toldOnSend = "and \(ScriptedAthlete.coachName) will be told then"
    /// The line under an answer's card once the server says it told the human coach.
    private static let toldLine = "\(ScriptedAthlete.coachName) has been told"
    /// The line over a send that waits on the pain.
    private static let painHint = "Pick a pain level to send."

    /// Signs the scripted athlete in and waits for home, which is their one thread.
    @MainActor
    private func launchIntoHome() -> XCUIApplication {
        let app = launchApp(.athlete)
        app.waitForAthleteHome()
        return app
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
    /// the form cannot be sent until the athlete picks one, which the line over the send says. The
    /// note is a field a tap on its margin writes in. Sent, the answer posts its card, which says the
    /// coach was told of the strong pain and that it can be changed; changing it changes the one
    /// answer of the day, and the coach, told once a day, stays told.
    @MainActor
    func testTheFormIsSentThenChangedFromItsCard() throws {
        let athlete = try serveAthlete()
        let app = launchIntoHome()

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
        XCTAssertTrue(app.staticTexts[Self.painHint].exists, "Nothing says why the send is off.")
        app.buttons["Strong"].tap()
        waitFor(send, NSPredicate(format: "enabled == true"), in: app, "Picking the pain did not enable the form.")
        XCTAssertTrue(
            app.staticTexts[Self.painHint].waitForNonExistence(timeout: UITestTimeout.step),
            "The line about the pain stayed once it was picked.")
        writeNote("Sore calf", in: app)
        auditScreen("Check-in sheet, pain picked", in: app)
        send.tap()

        waitUntil("The form never reached the server.") { athlete.checkIn.answers.count == 1 }
        XCTAssertTrue(athlete.checkIn.answers[0].contains("\"pain\":\"strong\""), athlete.checkIn.answers[0])
        XCTAssertTrue(athlete.checkIn.answers[0].contains("\"note\":\"Sore calf\""), athlete.checkIn.answers[0])
        XCTAssertTrue(app.navigationBars["Check-in"].waitForNonExistence(timeout: UITestTimeout.step))
        let card = app.element(containing: "Pain: strong")
        XCTAssertTrue(card.waitForExistence(timeout: UITestTimeout.step), "The answer's card never reached the thread.")
        waitFor(
            card, NSPredicate(format: "label CONTAINS %@", Self.toldLine), in: app,
            "The card does not say the coach was told of the strong pain.")
        auditScreen("Thread, check-in card", in: app)

        let edit = app.buttons["Edit your check-in answer"]
        XCTAssertTrue(edit.waitForExistence(timeout: UITestTimeout.step), "The card offers no way to change it.")
        edit.tap()
        XCTAssertTrue(app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step))
        app.buttons["Light"].tap()
        sendButton(app).tap()
        waitUntil("The change never reached the server.") { athlete.checkIn.answers.count == 2 }
        let changed = app.element(containing: "Pain: light")
        XCTAssertTrue(changed.waitForExistence(timeout: UITestTimeout.step), "The card did not change in place.")
        waitFor(
            changed, NSPredicate(format: "label CONTAINS %@", Self.toldLine), in: app,
            "The changed card no longer says the coach was told, though the server told them today.")
        XCTAssertEqual(athlete.count("PUT /api/me/check-in/answers/\(ScriptedCheckIn.answerID)"), 1)
    }

    /// Writes `words` in the note, reaching the field by its margin, under its words: the whole
    /// drawn field is the field.
    @MainActor
    private func writeNote(_ words: String, in app: XCUIApplication) {
        let note = noteField(app)
        XCTAssertTrue(note.waitForExistence(timeout: UITestTimeout.step), "No note field: \(app.debugDescription)")
        note.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(Self.underTheWords).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: UITestTimeout.step),
            "A tap on the field's margin did not open it.")
        note.typeText(words)
    }

    /// The note's field, a text field or a text view as the system draws a vertical one.
    @MainActor
    private func noteField(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "(elementType == %d OR elementType == %d) AND label == %@",
                XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue,
                "A word for \(ScriptedAthlete.coachName)")
        ).firstMatch
    }

    /// A point inside the note's drawn field, under the text field the words are typed in.
    private static let underTheWords = CGVector(dx: 0, dy: 6)

    /// An answer given with no network is kept, says it has not been sent and that it will go by
    /// itself, survives the app being closed, and goes when the network is back.
    @MainActor
    func testAnAnswerGivenOfflineWaitsAcrossARelaunchAndGoesByItself() throws {
        let athlete = try serveAthlete()
        athlete.checkIn.setOffline(true)
        let app = launchIntoHome()

        openCheckIn(app)
        app.buttons["None"].tap()
        sendButton(app).tap()
        XCTAssertTrue(
            app.element(containing: Self.queuedLine).waitForExistence(timeout: UITestTimeout.step),
            "The answer says nothing of being queued: \(app.debugDescription)")
        XCTAssertFalse(
            app.element(containing: Self.toldOnSend).exists, "An answer of no pain says the coach will be told.")
        auditScreen("Thread, check-in answer waiting to send", in: app)
        XCTAssertTrue(athlete.checkIn.answers.isEmpty, "The offline server saw the answer.")

        app.terminate()
        app.launch(as: .athlete)
        app.waitForAthleteHome()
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
        XCTAssertFalse(app.element(containing: Self.toldLine).exists, "An answer of no pain says the coach was told.")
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
        let app = launchApp(
            .athlete, arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.waitForAthleteHome()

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
        let note = noteField(app)
        app.scroll(form, to: note)
        XCTAssertTrue(note.isHittable, "The note's field cannot be scrolled clear: \(app.debugDescription)")
        auditScreen("Check-in sheet, note at the largest text size", in: app)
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
        waitFor(
            waiting, NSPredicate(format: "label CONTAINS %@", Self.toldOnSend), in: app,
            "The waiting strong pain does not say the coach will be told once it goes.")
        let waitingHeight = waiting.frame.height

        athlete.checkIn.setOffline(false)
        app.leaveAndReturn()
        let card = app.element(containing: "Pain: strong")
        XCTAssertTrue(
            app.element(containing: Self.queuedLine).waitForNonExistence(timeout: UITestTimeout.step),
            "The waiting line stayed after the answer was sent.")
        XCTAssertTrue(card.waitForExistence(timeout: UITestTimeout.step), "The card never reached the thread.")
        waitFor(
            card, NSPredicate(format: "label CONTAINS %@", Self.toldLine), in: app,
            "Once sent, the strong pain's card does not say the coach was told.")
        auditScreen("Thread, check-in card at the largest text size", in: app)
        XCTAssertGreaterThanOrEqual(
            waitingHeight, card.frame.height, "The waiting answer is shorter than its card: it is cut.")
    }

    /// Turning a check-in on asks the system for notifications; the hour it goes out from is the
    /// athlete's to choose and is written beside the cadence. The screen explains a check-in once,
    /// under the choices, with no header over them saying it again and no line repeating the
    /// checked cadence and the Time row.
    @MainActor
    func testTheHourOfTheCheckInIsChosenInSettings() throws {
        let athlete = try serveAthlete()
        let app = launchIntoHome()

        app.buttons["Profile and settings"].tap()
        let checkIns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check-ins'")).firstMatch
        XCTAssertTrue(checkIns.waitForExistence(timeout: UITestTimeout.step), "Settings list no check-ins.")
        checkIns.tap()
        let daily = app.buttons["Every morning"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: UITestTimeout.step), "The cadences are not offered.")
        XCTAssertTrue(app.element(containing: "writes first, in the morning").exists, "Nothing explains a check-in.")
        XCTAssertFalse(app.staticTexts["Choose how often your agent checks in"].exists, "The screen explains it twice.")
        auditScreen("Settings, Check-ins", in: app)
        daily.tap()
        waitUntil("The cadence never reached the server.") { athlete.checkIn.routine?.cadence == "daily" }
        NotificationPermission.allow()

        let hour = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Time'")).firstMatch
        XCTAssertTrue(hour.waitForExistence(timeout: UITestTimeout.step), "No hour is offered: \(app.debugDescription)")
        auditScreen("Settings, Check-ins with a daily cadence", in: app)
        XCTAssertFalse(
            app.element(containing: "Every morning at").exists,
            "A line under the choices repeats the cadence and the hour.")
        hour.tap()
        let seven = app.buttons.matching(NSPredicate(format: "label CONTAINS '7:00'")).firstMatch
        XCTAssertTrue(seven.waitForExistence(timeout: UITestTimeout.step), "7:00 is not offered.")
        auditScreen("Settings, check-in hour choices", in: app)
        seven.tap()
        waitUntil("The hour never reached the server.") { athlete.checkIn.routine?.hour == 7 }
    }
}
