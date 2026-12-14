// ABOUTME: End-to-end tests of what a coached member answers on the coach's screen: the one-time notices and the switches.
// ABOUTME: Each answer sends the write the web's Group info sends, is confirmed in the web's words, and a refusal is said.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachSharingUITests: XCTestCase {
    /// A member sharing with a human coach who never answered the coach's one-time notices finds
    /// them atop the coach's screen. Each answer sends the write the web sends for it, is confirmed
    /// as the web's toast words it, and its card goes while the others stay.
    @MainActor
    func testCoachNoticesTakeAnAnswerAndLeave() throws {
        let athlete = try serveAthlete()
        let app = openCoachScreen(athlete)
        defer { leave(app) }

        answer(
            NoticeTap(
                label: "Keep on", title: Self.missedSessionNotice, body: ["missed_session_check": true],
                path: Self.consents, confirmation: "Sharing updated"),
            in: app, athlete)
        // The confirmation was scrolled to, below the notices left: the list draws only the rows
        // on screen, so the first notice is scrolled back to before it is looked for.
        let assistant = app.element(Self.assistantNotice)
        app.scroll(app.topList, to: assistant, whenAbsent: .towardsStart)
        XCTAssertTrue(assistant.exists, "Answering one notice closed another. \(app.debugDescription)")
        answer(
            NoticeTap(
                label: "Not now", title: Self.routineDetectionNotice, body: ["routine_detection": false],
                path: Self.consents, confirmation: "Sharing updated"),
            in: app, athlete)
        answer(
            NoticeTap(
                label: "Keep sharing", title: Self.assistantNotice, body: ["consent": true], path: Self.sharing,
                confirmation: "Sharing on"),
            in: app, athlete)
        see(
            "\(ScriptedAthlete.coachName) sees your training, your plan and your messages here.", in: app,
            "Keeping sharing did not leave the member sharing.")
        auditScreen("Coach relationship, notices answered", in: app)
    }

    /// A notice's answer the server refuses is said under the notices, and the notice stays to be
    /// answered again.
    @MainActor
    func testARefusedAnswerIsSaidAndItsNoticeStays() throws {
        let athlete = try serveAthlete()
        athlete.coachNotices.refuseConsents()
        let app = openCoachScreen(athlete)
        defer { leave(app) }

        let keepOn = app.buttons["Keep on"]
        app.scroll(app.topList, to: keepOn)
        keepOn.tap()
        // The refusal is said right under the notice answered, beside the button tapped.
        let refusal = app.element(containing: "You don't have permission to do that.")
        XCTAssertTrue(
            refusal.waitForExistence(timeout: UITestTimeout.step),
            "The server's refusal is not said under its notice: \(app.debugDescription)")
        auditScreen("Coach notice, refused answer", in: app)
        XCTAssertEqual(athlete.bodies(of: "PUT", Self.consents).count, 1, "The refused answer was not sent once.")
        XCTAssertTrue(app.element(Self.missedSessionNotice).exists, "A refused answer closed its notice.")
        waitFor(
            keepOn, NSPredicate(format: "enabled == true"), in: app,
            "The notice cannot be answered again after a refusal.")
        XCTAssertFalse(app.element(containing: "Sharing updated").exists, "A refused answer is confirmed.")
    }

    /// The switches the web's Group info → Sharing writes write here too: routine detection sends
    /// `routine_detection` alone, and coach sharing turned off sends `consent: false`, after which
    /// the server owes no notice and the screen shows none.
    @MainActor
    func testTheSharingSwitchesWriteWhatTheWebWrites() throws {
        let athlete = try serveAthlete()
        let app = openCoachScreen(athlete)
        defer { leave(app) }

        let routine = flip("Tell \(ScriptedAthlete.coachName) when a break is unusual for you", in: app)
        wait(for: routine, value: "1", in: app, "Turning routine detection on did not hold.")
        XCTAssertEqual(
            sentBodies(athlete, Self.consents), [["routine_detection": true]],
            "The routine detection switch did not send the web's body.")
        XCTAssertTrue(
            app.element(containing: "Sharing updated").waitForExistence(timeout: UITestTimeout.step),
            "The switch's write is not confirmed.")

        // Stopping sharing closes every notice above, so the screen shortens under the switch:
        // the switch and its line are read again once scrolled back to.
        let sharing = flip("Share my training with my coach", in: app, whenAbsent: .towardsStart)
        see("Sharing off", in: app, from: .towardsStart, "Stopping sharing is not confirmed.")
        app.scroll(app.topList, to: sharing, whenAbsent: .towardsStart)
        wait(for: sharing, value: "0", in: app, "Stopping sharing did not hold.")
        auditScreen("Coach relationship, sharing off", in: app)
        XCTAssertEqual(
            sentBodies(athlete, Self.sharing), [["consent": false]], "The sharing switch did not send the web's body.")
        for notice in [Self.assistantNotice, Self.missedSessionNotice] {
            XCTAssertFalse(app.element(notice).exists, "\(notice) is still offered to a member who stopped sharing.")
        }

        // The read log sits below the switches, out of the first audit's view: it is scrolled to its
        // footer, so every read above it is on screen, and audited there.
        let readLogEnd = app.element(containing: "Each time your human coach's agent reads your data")
        app.scroll(app.topList, to: readLogEnd)
        XCTAssertTrue(readLogEnd.exists, "The coach's read log is not shown: \(app.debugDescription)")
        auditScreen("Coach relationship, read log", in: app)
    }

    // MARK: - Steps

    /// The coach's one-time notices, by their titles.
    private static let assistantNotice = "Your coach's AI tools"
    private static let missedSessionNotice = "Missed planned sessions"
    private static let routineDetectionNotice = "Unusual breaks"
    /// The member's routes the answers are put on.
    private static let member = "/api/groups/\(ScriptedAthlete.coachedGroupID)/members/me"
    private static let consents = member + "/coach-consents"
    private static let sharing = member + "/coach-sharing"

    /// One answer to a notice: the button, the notice it closes, and the write it sends.
    private struct NoticeTap {
        /// The button's label.
        let label: String
        /// The title of the notice it answers.
        let title: String
        /// The body the web sends for the same answer.
        let body: [String: Bool]
        /// The route the body is put on.
        let path: String
        /// The line confirming it once stored, which is drawn once the relationship is read again.
        let confirmation: String
    }

    /// Launches, signs in, opens Settings and the coach's screen, which leads with the notices.
    @MainActor
    private func openCoachScreen(_ athlete: ScriptedAthlete) -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        let profile = app.buttons["Profile and settings"]
        XCTAssertTrue(profile.waitForExistence(timeout: UITestTimeout.launch), "Home never opened.")
        profile.tap()
        let coach = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "\(ScriptedAthlete.coachName) · your coach")
        ).firstMatch
        XCTAssertTrue(coach.waitForExistence(timeout: UITestTimeout.step), "The coach is not listed.")
        coach.tap()
        XCTAssertTrue(
            app.element(Self.assistantNotice).waitForExistence(timeout: UITestTimeout.step),
            "The notice of the coach's AI tools does not lead the coach's screen: \(app.debugDescription)")
        return app
    }

    /// Back to Settings, then closed and signed out.
    @MainActor
    private func leave(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.closeSheet(timeout: UITestTimeout.step)
        app.signOut(timeout: UITestTimeout.step)
    }

    /// Taps `tap`'s button once it takes a tap, then checks the server received its body on `PUT`
    /// of its path, its notice is gone, and its confirmation is drawn.
    @MainActor
    private func answer(_ tap: NoticeTap, in app: XCUIApplication, _ athlete: ScriptedAthlete) {
        let (label, title, body, path) = (tap.label, tap.title, tap.body, tap.path)
        let sent = athlete.bodies(of: "PUT", path).count
        let button = app.buttons[label]
        // The notices left sit above a confirmation scrolled to before.
        app.scroll(app.topList, to: button, whenAbsent: .towardsStart)
        XCTAssertTrue(button.isHittable, "The notice answer \(label) cannot be tapped: \(app.debugDescription)")
        waitFor(button, NSPredicate(format: "enabled == true"), in: app, "The notice answer \(label) is disabled.")
        button.tap()
        waitFor(
            app.element(title), NSPredicate(format: "exists == false"), in: app,
            "\(label) did not close the notice \(title).")
        see(tap.confirmation, in: app, "\(label) is not confirmed under the notices left.")
        let bodies = sentBodies(athlete, path)
        XCTAssertEqual(bodies.count, sent + 1, "\(label) did not send exactly one PUT \(path).")
        XCTAssertEqual(bodies.last, body, "\(label) did not send the web's body.")
    }

    /// Scrolls to the switch whose label starts with `label` and flips it. The switch is drawn at
    /// the row's trailing edge; a tap on the row's middle lands on its words.
    @MainActor
    private func flip(
        _ label: String, in app: XCUIApplication, whenAbsent absent: ScrollDirection = .towardsEnd
    ) -> XCUIElement {
        let row = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        app.scroll(app.topList, to: row, whenAbsent: absent)
        waitFor(row, NSPredicate(format: "enabled == true"), in: app, "\(label) cannot be flipped.")
        if row.switches.firstMatch.exists {
            row.switches.firstMatch.tap()
        } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        }
        return row
    }

    /// Waits for the line containing `text` to be drawn, scrolling to it (down unless `absent`
    /// says otherwise): a confirmation stands under the notices left, which can fill more than a
    /// screen.
    @MainActor
    private func see(
        _ text: String, in app: XCUIApplication, from absent: ScrollDirection = .towardsEnd, _ failure: String
    ) {
        let line = app.element(containing: text)
        _ = line.waitForExistence(timeout: UITestTimeout.step)
        app.scroll(app.topList, to: line, whenAbsent: absent)
        XCTAssertTrue(line.exists, "\(failure) \(app.debugDescription)")
    }

    /// Waits until `row` shows `value` and is enabled again: a tapped switch shows the value asked
    /// for at once, disabled, and is enabled only once the write and the read after it ended, when
    /// the value is the server's.
    @MainActor
    private func wait(for row: XCUIElement, value: String, in app: XCUIApplication, _ failure: String) {
        waitFor(row, NSPredicate(format: "value == %@ AND enabled == true", value), in: app, failure)
    }

    /// The JSON bodies the server received on `PUT path`, in order.
    private func sentBodies(_ athlete: ScriptedAthlete, _ path: String) -> [[String: Bool]] {
        athlete.bodies(of: "PUT", path).map { body in
            // A body that is not a JSON object of booleans reads as `[:]`, which no expected body
            // equals, so the assertion comparing it fails and prints what was sent.
            (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Bool] ?? [:]
        }
    }
}
