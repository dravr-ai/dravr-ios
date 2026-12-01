// ABOUTME: End-to-end tests of the thread on a simulator: send, the footnote, stop, the reply, a failed turn and its retry.
// ABOUTME: Also reading back, the keyboard, a turn that moves to a new thread, and a reply's charts, table, plan and route.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class ThreadUITests: XCTestCase {
    /// Seconds allowed for a cold launch and a sign-in on a loaded CI simulator.
    private static let launchTimeout: TimeInterval = 60
    /// Seconds allowed for one step of a turn to reach the screen.
    private static let stepTimeout: TimeInterval = 20
    /// Screens scrolled at most to reach a card.
    private static let scrollAttempts = 8

    private var server: ScriptedServer?

    override func tearDown() {
        server?.stop()
        server = nil
        super.tearDown()
    }

    /// A message shows "Sending…" and the stop control until the server answers, the reply then
    /// streams in, and the read marker moves only once it has landed. A turn the server refused
    /// before it began offers Retry, and the retry lands its reply.
    @MainActor
    func testSendStreamsAReplyAndAFailedTurnRetries() throws {
        let hold = Gate()
        let first = "Your week was steady: three runs, all easy."
        let retried = "Rest tomorrow, then an easy hour on Sunday."
        let pierre = try serve(
            rows: ScriptedPierre.history(pairs: 2),
            turns: [
                .reply(first, hold: hold, slices: 6, pace: .milliseconds(150)), .refused,
                .reply(retried, hold: nil, slices: 3, pace: .milliseconds(100)),
            ])
        let app = launchIntoThread()
        defer { signOut(app) }

        let readsBefore = waitForReads(pierre, atLeast: 1)
        send("How was my week?", in: app)
        XCTAssertTrue(
            app.element(containing: "Sending…").waitForExistence(timeout: Self.stepTimeout),
            "The message carries no 'Sending…' footnote while the server has not answered.")
        let stop = app.buttons["Stop this reply"]
        XCTAssertTrue(stop.waitForExistence(timeout: Self.stepTimeout), "The send button did not become Stop.")
        XCTAssertEqual(reads(pierre), readsBefore, "The read marker moved while the reply was still being written.")

        hold.open()
        XCTAssertTrue(
            app.element(containing: first).waitForExistence(timeout: Self.stepTimeout), "The reply never arrived.")
        XCTAssertTrue(stop.waitForNonExistence(timeout: Self.stepTimeout), "Stop stayed after the reply ended.")
        XCTAssertFalse(app.element(containing: "Sending…").exists, "'Sending…' stayed after the reply arrived.")
        XCTAssertTrue(app.buttons["Send"].exists, "The composer did not offer Send again.")
        XCTAssertGreaterThan(waitForReads(pierre, atLeast: readsBefore + 1), readsBefore)

        send("And next week?", in: app)
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: Self.stepTimeout), "A refused turn offers no Retry.")
        XCTAssertTrue(
            app.element(containing: "Dravr is temporarily unavailable").exists,
            "The failed message does not say why it failed.")
        retry.tap()
        XCTAssertTrue(
            app.element(containing: retried).waitForExistence(timeout: Self.stepTimeout),
            "The retried turn's reply never arrived.")
        XCTAssertTrue(
            retry.waitForNonExistence(timeout: Self.stepTimeout), "Retry stayed after the retried turn landed.")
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
        let anchor = app.element(containing: "Answer 2.")
        XCTAssertTrue(anchor.isHittable, "The row read back is not on screen.")
        let before = anchor.frame.minY

        hold.open()
        XCTAssertTrue(
            app.buttons["Stop this reply"].waitForNonExistence(timeout: Self.stepTimeout), "The reply never finished.")
        XCTAssertEqual(anchor.frame.minY, before, accuracy: 1, "The streaming reply moved the line being read.")
        XCTAssertTrue(latest.exists, "The way down went away while the reader was still reading back.")

        latest.tap()
        XCTAssertTrue(
            latest.waitForNonExistence(timeout: Self.stepTimeout),
            "The way down stayed after it brought the end into view.")
        XCTAssertTrue(app.element(containing: reply).isHittable, "The way down did not bring the reply into view.")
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
        XCTAssertTrue(
            latest.waitForNonExistence(timeout: Self.stepTimeout),
            "The way down stayed after it brought the end into view.")
    }

    /// A reply read from history draws what its row stores: the chart and the table as one element
    /// each that says what they show, and the plan card with its goal race, its season and a
    /// session whose evidence chip opens the sheet behind it.
    @MainActor
    func testReplyDrawsItsChartTableAndPlan() throws {
        let stored = try capturedSceneRow()
        _ = try serve(
            rows: [
                ScriptedPierre.Row(
                    id: "scene-q", role: "user", content: "Show me my load.", createdAt: .now.addingTimeInterval(-120)),
                ScriptedPierre.Row(
                    id: "scene-a", role: "assistant", content: stored.content,
                    createdAt: .now.addingTimeInterval(-60), sceneBlocks: stored.sceneBlocks),
            ], turns: [])
        let app = launchIntoThread()
        defer { signOut(app) }

        let chart = app.descendants(matching: .any)["Chart: Charge sur six semaines"]
        XCTAssertTrue(chart.waitForExistence(timeout: Self.stepTimeout), "The reply's chart is not on the screen.")
        XCTAssertFalse(app.element(containing: "⟦viz").exists, "A chart marker reached the reader as text.")
        let row = app.element(containing: "Séance Sortie longue, Distance 24.5")
        XCTAssertTrue(row.exists, "The reply's table row is not one element that reads its cells with their headers.")

        let evidence = app.buttons["Transposed from another sport"]
        scrollTo(evidence, in: app)
        XCTAssertTrue(
            app.element(containing: "Goal race, Parkrun PB").exists, "The plan card does not name the goal race.")
        XCTAssertTrue(evidence.isHittable, "The session's evidence chip is not a button on the screen.")
        XCTAssertGreaterThanOrEqual(
            evidence.frame.minY, app.navigationBars.firstMatch.frame.maxY,
            "The evidence chip is still under the top bar, where a tap lands on the bar.")
        evidence.tap()
        let sheet = app.navigationBars["The evidence behind this session"]
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.stepTimeout), "The evidence chip did not open the sheet.")
        XCTAssertTrue(
            app.element(containing: "reaches this one through the transposition rules").exists,
            "The sheet does not say why the chip cites no study.")
        sheet.buttons.firstMatch.tap()
        XCTAssertTrue(
            sheet.waitForNonExistence(timeout: Self.stepTimeout), "The evidence sheet stayed after its confirm button.")
    }

    /// A reply with a route draws a map card that says what it shows and who draws it, keeps both
    /// through a return to the foreground (where a failed map asks again), and a tap on the map
    /// opens it full screen with a way back.
    @MainActor
    func testReplyDrawsItsRouteAndOpensItFullScreen() throws {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "photograveur.route-loop", withExtension: "json"),
            "The captured route is not in the test bundle.")
        let route = try XCTUnwrap(String(bytes: Data(contentsOf: url), encoding: .utf8))
        _ = try serve(
            rows: [
                ScriptedPierre.Row(
                    id: "route-q", role: "user", content: "Show me the loop.", createdAt: .now.addingTimeInterval(-120)),
                ScriptedPierre.Row(
                    id: "route-a", role: "assistant", content: "Here is the loop you rode.",
                    createdAt: .now.addingTimeInterval(-60), sceneBlocks: "[\(route)]"),
            ], turns: [])
        let app = launchIntoThread()
        defer { signOut(app) }

        let map = app.element(containing: "Map of the recorded route: Tour du Mont-Royal")
        XCTAssertTrue(map.waitForExistence(timeout: Self.stepTimeout), "The reply's route is not on the screen.")
        XCTAssertTrue(
            app.element(containing: "Apple Maps draws this map and receives the area shown").exists,
            "The card does not say who draws the map and what they receive.")
        XCTAssertTrue(map.isHittable, "The map is not a control on the screen.")

        // A return to the foreground is when a card whose map failed asks Apple Maps again; the
        // card, its attribution line and its tap must come through it whatever the map did.
        XCUIDevice.shared.press(.home)
        let left = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "state != %d", XCUIApplication.State.runningForeground.rawValue),
            object: app)
        XCTAssertEqual(
            XCTWaiter.wait(for: [left], timeout: Self.stepTimeout), .completed, "The app did not leave the foreground.")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: Self.stepTimeout), "The app did not come back.")
        XCTAssertTrue(map.waitForExistence(timeout: Self.stepTimeout), "The route left the screen after the return.")
        XCTAssertTrue(
            app.element(containing: "Apple Maps draws this map and receives the area shown").exists,
            "The card lost who draws the map after the return to the foreground.")
        map.tap()
        let screen = app.navigationBars["Tour du Mont-Royal"]
        XCTAssertTrue(screen.waitForExistence(timeout: Self.stepTimeout), "The map did not open full screen.")
        screen.buttons.firstMatch.tap()
        XCTAssertTrue(
            screen.waitForNonExistence(timeout: Self.stepTimeout), "The full-screen map stayed after its close button.")
    }

    // MARK: - Driving the app

    /// The text and stored scene blocks of the captured reply the platform's engine resolved.
    private func capturedSceneRow() throws -> (content: String, sceneBlocks: String) {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "scene-blocks.message", withExtension: "json"),
            "The captured scene row is not in the test bundle.")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return (
            try XCTUnwrap(object["content"] as? String), try XCTUnwrap(object["scene_blocks"] as? String)
        )
    }

    /// Scrolls the transcript back until `target` sits wholly below the top bar, or gives up after
    /// a few drags. `isHittable` alone is not enough: the transcript scrolls under the bar, and an
    /// element there counts as hittable while a tap at its centre lands on the bar (on an iPhone
    /// Air the thread opened with the evidence chip at y 46–90, under a bar ending at 122). Each
    /// drag is held before it lifts, so the transcript moves by the drag alone and never flings the
    /// target past the clear area.
    @MainActor
    private func scrollTo(_ target: XCUIElement, in app: XCUIApplication) {
        let transcript = app.scrollViews.firstMatch
        let bar = app.navigationBars.firstMatch
        var attempts = 0
        while !(target.isHittable && target.frame.minY >= bar.frame.maxY), attempts < Self.scrollAttempts {
            let start = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let end = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            attempts += 1
        }
    }

    /// Starts the scripted server on the port the app was built against.
    private func serve(
        rows: [ScriptedPierre.Row], turns: [TurnScript], markLatency: Duration = .zero
    ) throws -> ScriptedPierre {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(rows: rows, turns: turns, issuer: address.baseURL, markLatency: markLatency)
        server = try ScriptedServer.start(port: address.port, timeout: Self.stepTimeout, router: pierre.answer)
        return pierre
    }

    /// Launches the app and signs in through the hosted page when no session was kept.
    @MainActor
    private func launchIntoThread() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += XCUIApplication.englishLaunchArguments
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

    /// A turn that moves the person to another thread (`/group create`, which files the new
    /// group's chat beside the thread) is followed: the shell opens the new thread in place of the
    /// one the turn ran in.
    @MainActor
    func testATurnThatRotatesOpensTheNewThread() throws {
        let pierre = try serve(rows: ScriptedPierre.history(pairs: 2), turns: [.rotate])
        let app = launchIntoThread()
        defer { signOut(app) }

        send("/group create Fresh start", in: app)
        XCTAssertTrue(
            app.element(containing: ScriptedPierre.rotatedTitle).waitForExistence(timeout: Self.stepTimeout),
            "The shell stayed on the thread the turn left; it shows: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(containing: "Question 0").waitForNonExistence(timeout: Self.stepTimeout),
            "The old thread's rows are still on screen.")
        XCTAssertTrue(
            pierre.requests.contains("GET /api/chat/conversations/\(ScriptedPierre.rotatedConversationID)/messages"),
            "The new thread was never read.")
    }

    /// A turn no model answered ends on the server's `failed` frame, and the server files the
    /// question with its own apology as the reply: the thread shows that reply under the question,
    /// keeps the question once, and offers no Retry for a question the server already holds.
    @MainActor
    func testATurnNoModelAnsweredShowsTheServersReplyAndNoRetry() throws {
        _ = try serve(rows: ScriptedPierre.history(pairs: 2), turns: [.unavailable])
        let app = launchIntoThread()
        defer { signOut(app) }

        send("How was my week?", in: app)
        XCTAssertTrue(
            app.element(containing: "I can't answer right now").waitForExistence(timeout: Self.stepTimeout),
            "The reply the server filed for the failed turn is not in the thread.")
        XCTAssertEqual(
            app.descendants(matching: .any).matching(
                NSPredicate(format: "label BEGINSWITH %@", "You, How was my week?")
            )
            .count, 1, "The question is not in the thread exactly once.")
        // The turn's own Retry is drawn in the transcript; a refresh bar's, over it, answers a read.
        let transcript = app.scrollViews.containing(
            NSPredicate(format: "label BEGINSWITH %@", "You, How was my week?")
        ).firstMatch
        XCTAssertTrue(transcript.exists, "The thread's transcript is not on screen.")
        XCTAssertFalse(
            transcript.buttons["Retry"].exists, "A question the server holds is offered for a second send.")
        XCTAssertFalse(
            app.element(containing: "Dravr is temporarily unavailable").exists,
            "The turn still reads as failed although the server answered it.")
    }

    /// CI run 46329100609 read "You're offline" over this thread while the scripted server was up:
    /// the read that follows the failed turn lands the server's rows over the pending one, and the
    /// mark of the read marker still in flight for the row before them is cancelled with its view
    /// task. A slow mark makes that order certain; a cancelled request is no failed read.
    @MainActor
    func testAReadMarkOvertakenByTheTurnsRowsLeavesNoOfflineBar() throws {
        let pierre = try serve(rows: ScriptedPierre.history(pairs: 2), turns: [.unavailable], markLatency: .seconds(3))
        let app = launchIntoThread()
        defer { signOut(app) }

        send("How was my week?", in: app)
        XCTAssertTrue(
            app.element(containing: "I can't answer right now").waitForExistence(timeout: Self.stepTimeout),
            "The reply the server filed for the failed turn is not in the thread.")
        XCTAssertFalse(
            app.element(containing: "You're offline").waitForExistence(timeout: Self.markSettleTimeout),
            "A read-marker mark the app cancelled reads as being offline.")
        XCTAssertGreaterThanOrEqual(reads(pierre), 2, "The thread was not marked read again once the turn landed.")
    }

    /// Longer than a slow mark takes, so a mark cancelled or answered meanwhile has said its last.
    private static let markSettleTimeout: TimeInterval = 6

    /// Drags the transcript down from its upper half, above where the keyboard sits, until its
    /// first rows are on screen.
    @MainActor
    private func scrollBack(_ app: XCUIApplication) {
        let transcript = transcriptView(app)
        let top = app.element(containing: "Question 0")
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
            app.scrollViews.firstMatch.swipeDown()
        }
        app.signOut(timeout: Self.stepTimeout)
    }

    // MARK: - Reading the screen and the server

    private func reads(_ pierre: ScriptedPierre) -> Int {
        let path = "POST /api/chat/conversations/\(ScriptedPierre.conversationID)/read"
        return pierre.requests.count(where: { $0 == path })
    }

    /// Waits until the read marker has been posted `count` times, and returns how many times it was.
    private func waitForReads(_ pierre: ScriptedPierre, atLeast count: Int) -> Int {
        let reached = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.reads(pierre) >= count }, object: nil)
        _ = XCTWaiter.wait(for: [reached], timeout: Self.stepTimeout)
        return reads(pierre)
    }
}
