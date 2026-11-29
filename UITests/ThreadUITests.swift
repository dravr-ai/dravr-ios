// ABOUTME: End-to-end tests of the thread on a simulator: send, the footnote, stop, the reply, a failed turn and its retry.
// ABOUTME: Also reading back: the way down appears in the dock, a streaming reply holds what is read, the keyboard counts.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ThreadUITests: XCTestCase {
    /// Seconds allowed for a cold launch and a sign-in on a loaded CI simulator.
    private static let launchTimeout: TimeInterval = 60
    /// Seconds allowed for one step of a turn to reach the screen.
    private static let stepTimeout: TimeInterval = 20
    /// Pins the interface language so the assertions below match the English catalog values.
    private static let englishLaunchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    private var server: ScriptedServer?

    override func tearDown() {
        server?.stop()
        server = nil
        super.tearDown()
    }

    /// A message shows "Sending…" and the stop control until the server answers, the reply then
    /// streams in, and the read marker moves only once it has landed. A turn no model answered
    /// offers Retry, and the retry lands its reply.
    @MainActor
    func testSendStreamsAReplyAndAFailedTurnRetries() throws {
        let hold = Gate()
        let first = "Your week was steady: three runs, all easy."
        let retried = "Rest tomorrow, then an easy hour on Sunday."
        let pierre = try serve(
            rows: ScriptedPierre.history(pairs: 2),
            turns: [
                .reply(first, hold: hold, slices: 6, pace: .milliseconds(150)), .unavailable,
                .reply(retried, hold: nil, slices: 3, pace: .milliseconds(100)),
            ])
        let app = launchIntoThread()
        defer { signOut(app) }

        let readsBefore = waitForReads(pierre, atLeast: 1)
        send("How was my week?", in: app)
        XCTAssertTrue(
            element(app, containing: "Sending…").waitForExistence(timeout: Self.stepTimeout),
            "The message carries no 'Sending…' footnote while the server has not answered.")
        let stop = app.buttons["Stop this reply"]
        XCTAssertTrue(stop.waitForExistence(timeout: Self.stepTimeout), "The send button did not become Stop.")
        XCTAssertEqual(reads(pierre), readsBefore, "The read marker moved while the reply was still being written.")

        hold.open()
        XCTAssertTrue(
            element(app, containing: first).waitForExistence(timeout: Self.stepTimeout), "The reply never arrived.")
        XCTAssertTrue(waitForAbsence(stop), "Stop stayed after the reply ended.")
        XCTAssertFalse(element(app, containing: "Sending…").exists, "'Sending…' stayed after the reply arrived.")
        XCTAssertTrue(app.buttons["Send"].exists, "The composer did not offer Send again.")
        XCTAssertGreaterThan(waitForReads(pierre, atLeast: readsBefore + 1), readsBefore)

        send("And next week?", in: app)
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: Self.stepTimeout), "A turn no model answered offers no Retry.")
        XCTAssertTrue(
            element(app, containing: "Dravr is temporarily unavailable").exists,
            "The failed message does not say why it failed.")
        retry.tap()
        XCTAssertTrue(
            element(app, containing: retried).waitForExistence(timeout: Self.stepTimeout),
            "The retried turn's reply never arrived.")
        XCTAssertTrue(waitForAbsence(retry), "Retry stayed after the retried turn landed.")
    }

    /// Scrolled back, the reader is offered the way down in the dock, and a reply streaming
    /// meanwhile leaves the line they are reading where it is. The way down brings the reply
    /// into view and goes away.
    @MainActor
    func testReadingBackHoldsPositionAndOffersTheWayDown() throws {
        let hold = Gate()
        let reply = "Here is the long answer, written slowly enough to watch it grow while you read back."
        _ = try serve(
            rows: ScriptedPierre.history(pairs: 15),
            turns: [.reply(reply, hold: hold, slices: 10, pace: .milliseconds(200))])
        let app = launchIntoThread()
        defer { signOut(app) }

        let latest = app.buttons["Latest messages"]
        XCTAssertFalse(latest.exists, "The way down is offered although the thread opened at its end.")
        send("Tell me everything.", in: app)
        XCTAssertTrue(app.buttons["Stop this reply"].waitForExistence(timeout: Self.stepTimeout))

        scrollBack(app)
        XCTAssertTrue(latest.waitForExistence(timeout: Self.stepTimeout), "Reading back offers no way down.")
        let anchor = element(app, containing: "Answer 2.")
        XCTAssertTrue(anchor.isHittable, "The row read back is not on screen.")
        let before = anchor.frame.minY

        hold.open()
        XCTAssertTrue(waitForAbsence(app.buttons["Stop this reply"]), "The reply never finished.")
        XCTAssertEqual(anchor.frame.minY, before, accuracy: 1, "The streaming reply moved the line being read.")
        XCTAssertTrue(latest.exists, "The way down went away while the reader was still reading back.")

        latest.tap()
        XCTAssertTrue(waitForAbsence(latest), "The way down stayed after it brought the end into view.")
        XCTAssertTrue(element(app, containing: reply).isHittable, "The way down did not bring the reply into view.")
    }

    /// With the keyboard up, a thread of about two screens read from its top is not taken for one
    /// read to its end: the way down is offered, and taken.
    @MainActor
    func testKeyboardUpShortThreadReadFromTheTopOffersTheWayDown() throws {
        _ = try serve(rows: ScriptedPierre.history(pairs: 6), turns: [])
        let app = launchIntoThread()
        defer { signOut(app) }

        composer(app).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: Self.stepTimeout), "The keyboard never rose.")
        let latest = app.buttons["Latest messages"]
        XCTAssertFalse(latest.exists, "The way down is offered at the end of the thread.")

        scrollBack(app)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Reading back dismissed the keyboard the test needs up.")
        XCTAssertTrue(
            latest.waitForExistence(timeout: Self.stepTimeout),
            "Read from its top with the keyboard up, the thread offers no way down.")
        latest.tap()
        XCTAssertTrue(waitForAbsence(latest), "The way down stayed after it brought the end into view.")
    }

    // MARK: - Driving the app

    /// Starts the scripted server on the port the app was built against.
    private func serve(rows: [ScriptedPierre.Row], turns: [TurnScript]) throws -> ScriptedPierre {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(rows: rows, turns: turns, issuer: address.baseURL)
        server = try ScriptedServer.start(port: address.port, timeout: Self.stepTimeout, router: pierre.answer)
        return pierre
    }

    /// Launches the app and signs in through the hosted page when no session was kept.
    @MainActor
    private func launchIntoThread() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += Self.englishLaunchArguments
        app.launch()
        let field = composer(app)
        let signIn = app.buttons["Sign in"]
        let deadline = Date.now.addingTimeInterval(Self.launchTimeout)
        while Date.now < deadline, !field.exists, !signIn.exists {
            _ = field.waitForExistence(timeout: 1)
        }
        if signIn.exists {
            signIn.tap()
        }
        XCTAssertTrue(field.waitForExistence(timeout: Self.launchTimeout), "The thread never opened.")
        return app
    }

    @MainActor
    private func composer(_ app: XCUIApplication) -> XCUIElement {
        let label = "Message to \(ScriptedPierre.agentName)"
        return app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "(elementType == %d OR elementType == %d) AND label == %@",
                    XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue, label)
            )
            .firstMatch
    }

    @MainActor
    private func send(_ text: String, in app: XCUIApplication) {
        let field = composer(app)
        field.tap()
        field.typeText(text)
        app.buttons["Send"].tap()
    }

    /// Drags the transcript down from its upper half, above where the keyboard sits, until its
    /// first rows are on screen.
    @MainActor
    private func scrollBack(_ app: XCUIApplication) {
        let transcript = transcriptView(app)
        let top = element(app, containing: "Question 0")
        for _ in 0..<8 where !(top.exists && top.isHittable) {
            let start = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
            let end = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.2)
        }
    }

    /// The thread's scroll view: the one holding the rows, not the keyboard's or the composer's.
    @MainActor
    private func transcriptView(_ app: XCUIApplication) -> XCUIElement {
        app.scrollViews.containing(NSPredicate(format: "label CONTAINS %@", "Question 0")).firstMatch
    }

    /// Signs out, so the next launch on this simulator starts with no session, as the launch
    /// test expects.
    @MainActor
    private func signOut(_ app: XCUIApplication) {
        if app.keyboards.firstMatch.exists {
            transcriptView(app).swipeDown()
        }
        let profile = app.buttons["Profile and settings"]
        guard profile.waitForExistence(timeout: Self.stepTimeout) else {
            XCTFail("The profile button is missing, so the session could not be ended.")
            return
        }
        profile.tap()
        let signOut = app.buttons["Sign Out"].firstMatch
        XCTAssertTrue(signOut.waitForExistence(timeout: Self.stepTimeout), "Settings offer no sign-out.")
        signOut.tap()
        let confirm = app.buttons.matching(identifier: "Sign Out")
        let deadline = Date.now.addingTimeInterval(Self.stepTimeout)
        while Date.now < deadline, confirm.count < 2 {
            _ = confirm.element(boundBy: 1).waitForExistence(timeout: 1)
        }
        confirm.element(boundBy: confirm.count - 1).tap()
        XCTAssertTrue(
            app.buttons["Sign in"].waitForExistence(timeout: Self.stepTimeout), "Signing out did not reach sign-in.")
    }

    // MARK: - Reading the screen and the server

    @MainActor
    private func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func waitForAbsence(_ element: XCUIElement) -> Bool {
        element.waitForNonExistence(timeout: Self.stepTimeout)
    }

    private func reads(_ pierre: ScriptedPierre) -> Int {
        let path = "POST /api/chat/conversations/\(ScriptedPierre.conversationID)/read"
        return pierre.requests.count(where: { $0 == path })
    }

    /// Waits until the read marker has been posted `count` times, and returns how many times it was.
    private func waitForReads(_ pierre: ScriptedPierre, atLeast count: Int) -> Int {
        let deadline = Date.now.addingTimeInterval(Self.stepTimeout)
        while Date.now < deadline, reads(pierre) < count {
            RunLoop.current.run(until: .now.addingTimeInterval(0.2))
        }
        return reads(pierre)
    }
}
