// ABOUTME: End-to-end tests of what a coached member answers on the coach's screen: the one-time notices and the switches.
// ABOUTME: An answer that shares more shows its whole text first; each sends the web's write and is confirmed or refused.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachSharingUITests: XCTestCase {
    /// A member sharing with a human coach who never answered the coach's one-time notices finds
    /// them under the summary, each a short statement with its whole text a tap away. An answer
    /// that keeps a sharing shows that whole text in a sheet and is sent only once allowed there;
    /// cancelled, it sends nothing. Each answer sends the write the web sends for it, is confirmed
    /// as the web's toast words it, and its card goes while the others stay.
    @MainActor
    func testCoachNoticesTakeAnAnswerAndLeave() throws {
        let athlete = try serveAthlete()
        let app = openCoachScreen(athlete)

        let coach = ScriptedAthlete.coachName
        see("\(coach) sees: your training, your plan, and your messages.", in: app, "The summary is not drawn.")
        see("Not shared: your wellness data and your health records.", in: app, "The summary omits what is held back.")
        see("\(coach) is told when you miss planned sessions.", in: app, "A notice is not stated in short.")
        XCTAssertFalse(
            app.element(containing: "Dravr compares your planned sessions").exists,
            "A notice's whole text is drawn before it is asked for.")
        let details = app.buttons.matching(NSPredicate(format: "label == %@", Self.details)).firstMatch
        app.scroll(app.topList, to: details, whenAbsent: .towardsStart)
        details.tap()
        see("may process it outside Québec", in: app, "What this shares does not open the notice's whole text.")
        auditScreen("Coach relationship, a notice's whole text open", in: app)

        let keepOn = app.buttons["Keep on"]
        app.scroll(app.topList, to: keepOn)
        keepOn.tap()
        readSheet(Self.missedSessions, saying: "Dravr compares your planned sessions", in: app)
        auditScreen("Coach notice, consent sheet", in: app)
        app.buttons["Cancel"].firstMatch.tap()
        waitFor(
            app.buttons[Self.allow], NSPredicate(format: "exists == false"), in: app, "Cancel did not close the sheet.")
        XCTAssertTrue(sentBodies(athlete, Self.consents).isEmpty, "A cancelled answer was sent.")
        // The list draws only the rows on screen, and the notice sits above its answers.
        let missed = app.element(containing: Self.missedSessionNotice)
        app.scroll(app.topList, to: missed, whenAbsent: .towardsStart)
        XCTAssertTrue(missed.exists, "A cancelled answer closed its notice.")

        answer(
            NoticeTap(
                label: "Keep on", notice: Self.missedSessionNotice, body: ["missed_session_check": true],
                path: Self.consents, confirmation: "Sharing updated", asksFirst: true),
            in: app, athlete, from: .towardsStart)
        // The confirmation was scrolled to, below the notices left: the list draws only the rows
        // on screen, so the first notice is scrolled back to before it is looked for.
        let assistant = app.element(containing: Self.assistantNotice)
        app.scroll(app.topList, to: assistant, whenAbsent: .towardsStart)
        XCTAssertTrue(assistant.exists, "Answering one notice closed another. \(app.debugDescription)")
        answer(
            NoticeTap(
                label: "Not now", notice: Self.routineDetectionNotice, body: ["routine_detection": false],
                path: Self.consents, confirmation: "Sharing updated", asksFirst: false),
            in: app, athlete, from: .towardsEnd)
        answer(
            NoticeTap(
                label: "Keep sharing", notice: Self.assistantNotice, body: ["consent": true], path: Self.sharing,
                confirmation: "Sharing on", asksFirst: true),
            in: app, athlete, from: .towardsStart)
        see(
            "\(coach) sees: your training, your plan, and your messages.", in: app, from: .towardsStart,
            "Keeping sharing did not leave the member sharing.")
        auditScreen("Coach relationship, notices answered", in: app)
    }

    /// A notice's answer the server refuses as a grant made outside Dravr's app is said under the
    /// notices, in words that say nothing changed and where to make the choice, and the notice
    /// stays to be answered again.
    @MainActor
    func testARefusedAnswerIsSaidAndItsNoticeStays() throws {
        let athlete = try serveAthlete()
        athlete.coachNotices.refuseConsents()
        let app = openCoachScreen(athlete)

        let keepOn = app.buttons["Keep on"]
        app.scroll(app.topList, to: keepOn)
        keepOn.tap()
        readSheet(Self.missedSessions, saying: "Dravr compares your planned sessions", in: app)
        app.buttons[Self.allow].tap()
        // The refusal is said right under the notice answered, beside the button tapped, which
        // can sit below the screen's foot: the list draws only the rows on screen.
        see(
            "Nothing changed: Dravr couldn't confirm this choice came from its app.", in: app,
            "The server's refusal is not said under its notice.")
        auditScreen("Coach notice, refused answer", in: app)
        XCTAssertEqual(athlete.bodies(of: "PUT", Self.consents).count, 1, "The refused answer was not sent once.")
        see(Self.missedSessionNotice, in: app, from: .towardsStart, "A refused answer closed its notice.")
        app.scroll(app.topList, to: keepOn)
        waitFor(
            keepOn, NSPredicate(format: "enabled == true"), in: app,
            "The notice cannot be answered again after a refusal.")
        XCTAssertFalse(app.element(containing: "Sharing updated").exists, "A refused answer is confirmed.")
    }

    /// The switches the web's Group info → Sharing writes write here too, each a name and one
    /// line. Turning one on shows its whole text first and sends nothing until allowed: routine
    /// detection then sends `routine_detection` alone, and a cancelled AI-tools switch sends
    /// nothing and stays off. Coach sharing turned off is sent at once, `consent: false`, after
    /// which the server owes no notice, the screen shows none, and the summary says the coach sees
    /// nothing.
    @MainActor
    func testTheSharingSwitchesWriteWhatTheWebWrites() throws {
        let athlete = try serveAthlete()
        let app = openCoachScreen(athlete)

        let routine = flip(Self.unusualBreaks, in: app)
        readSheet(
            Self.unusualBreaks, saying: "Dravr learns your usual pattern from your last 8 weeks", in: app)
        XCTAssertTrue(sentBodies(athlete, Self.consents).isEmpty, "Turning routine detection on was sent unasked.")
        app.buttons[Self.allow].tap()
        wait(for: routine, value: "1", in: app, "Turning routine detection on did not hold.")
        XCTAssertEqual(
            sentBodies(athlete, Self.consents), [["routine_detection": true]],
            "The routine detection switch did not send the web's body.")
        XCTAssertTrue(
            app.element(containing: "Sharing updated").waitForExistence(timeout: UITestTimeout.step),
            "The switch's write is not confirmed.")

        let tools = flip("Group overview in AI tools", in: app, whenAbsent: .towardsStart)
        readSheet("Group overview in AI tools", saying: "is your express consent", in: app)
        auditScreen("Coach relationship, AI tools consent sheet", in: app)
        app.buttons["Cancel"].firstMatch.tap()
        wait(for: tools, value: "0", in: app, "A cancelled AI-tools switch did not stay off.")
        XCTAssertEqual(sentBodies(athlete, Self.consents).count, 1, "A cancelled AI-tools switch was sent.")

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
            XCTAssertFalse(
                app.element(containing: notice).exists, "\(notice) is still offered to a member who stopped sharing.")
        }
        see(
            "Neither do \(ScriptedAthlete.coachName)'s AI tools.", in: app, from: .towardsStart,
            "The summary does not say the coach's AI tools lost access too.")

        // The read log sits below the switches, out of the first audit's view: it is scrolled to its
        // footer, so every read above it is on screen, and audited there.
        let readLogEnd = app.element(containing: "Each time your human coach's agent reads your data")
        app.scroll(app.topList, to: readLogEnd)
        XCTAssertTrue(readLogEnd.exists, "The coach's read log is not shown: \(app.debugDescription)")
        XCTAssertTrue(app.element(containing: "Read your training").exists, "A read does not say what it reached.")
        auditScreen("Coach relationship, read log", in: app)
    }

    // MARK: - Steps

    /// The coach's one-time notices, by their short statements: their titles also name the two
    /// checks' switches and their consent sheets.
    private static var assistantNotice: String {
        "\(ScriptedAthlete.coachName)'s AI tools, such as Claude, can read your training and your plan by name."
    }
    private static var missedSessionNotice: String {
        "\(ScriptedAthlete.coachName) is told when you miss planned sessions. This is on unless you turn it off."
    }
    private static var routineDetectionNotice: String {
        "Dravr can tell \(ScriptedAthlete.coachName) when a break is longer than usual for you."
    }
    /// The title of the AI tools' notice, which leads the notices.
    private static let assistantTitle = "Your coach's AI tools"
    /// The two checks, by the name their notice, switch and consent sheet share.
    private static let missedSessions = "Missed planned sessions"
    private static let unusualBreaks = "Unusual breaks"
    /// The disclosure that opens a choice's whole text.
    private static let details = "What this shares"
    /// The consent sheet's answer that grants (`CoachConsentSheet.allowIdentifier`).
    private static let allow = "coach-consent-allow"
    /// The member's routes the answers are put on.
    private static let member = "/api/groups/\(ScriptedAthlete.coachedGroupID)/members/me"
    private static let consents = member + "/coach-consents"
    private static let sharing = member + "/coach-sharing"

    /// One answer to a notice: the button, the notice it closes, and the write it sends.
    private struct NoticeTap {
        /// The button's label.
        let label: String
        /// The short statement of the notice it answers.
        let notice: String
        /// The body the web sends for the same answer.
        let body: [String: Bool]
        /// The route the body is put on.
        let path: String
        /// The line confirming it once stored, which is drawn once the relationship is read again.
        let confirmation: String
        /// Whether the answer keeps a sharing, so the consent sheet shows the notice's whole text
        /// and the answer is sent only once allowed there.
        let asksFirst: Bool
    }

    /// Launches, signs in, opens Settings and the coach's screen, titled with the coach's name,
    /// which leads with the summary and the notices under it.
    @MainActor
    private func openCoachScreen(_ athlete: ScriptedAthlete) -> XCUIApplication {
        let app = launchApp(.athlete)
        app.openSettingsFromHome()
        let coach = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "\(ScriptedAthlete.coachName) · your coach")
        ).firstMatch
        XCTAssertTrue(coach.waitForExistence(timeout: UITestTimeout.step), "The coach is not listed.")
        coach.tap()
        XCTAssertTrue(
            app.navigationBars[ScriptedAthlete.coachName].waitForExistence(timeout: UITestTimeout.step),
            "The coach's screen is not titled with the coach's name: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(Self.assistantTitle).waitForExistence(timeout: UITestTimeout.step),
            "The notice of the coach's AI tools is not on the coach's screen: \(app.debugDescription)")
        return app
    }

    /// Waits for the consent sheet titled `title`, then checks it shows the whole text, of which
    /// `text` is a part, and offers the answer that grants.
    @MainActor
    private func readSheet(_ title: String, saying text: String, in app: XCUIApplication) {
        XCTAssertTrue(
            app.navigationBars[title].waitForExistence(timeout: UITestTimeout.step),
            "The answer did not ask first in a sheet titled \(title): \(app.debugDescription)")
        XCTAssertTrue(app.element(containing: text).exists, "The consent sheet does not show the whole text.")
        XCTAssertTrue(app.buttons[Self.allow].exists, "The consent sheet offers no answer that grants.")
    }

    /// Taps `tap`'s button once it takes a tap, scrolling to it in `absent`'s direction when it
    /// is not drawn, allows it on the consent sheet when it asks first, then checks the server
    /// received its body on `PUT` of its path, its notice is gone, and its confirmation is drawn.
    @MainActor
    private func answer(
        _ tap: NoticeTap, in app: XCUIApplication, _ athlete: ScriptedAthlete, from absent: ScrollDirection
    ) {
        let (label, notice, body, path) = (tap.label, tap.notice, tap.body, tap.path)
        let sent = athlete.bodies(of: "PUT", path).count
        let button = app.buttons[label]
        app.scroll(app.topList, to: button, whenAbsent: absent)
        XCTAssertTrue(button.isHittable, "The notice answer \(label) cannot be tapped: \(app.debugDescription)")
        waitFor(button, NSPredicate(format: "enabled == true"), in: app, "The notice answer \(label) is disabled.")
        button.tap()
        if tap.asksFirst {
            XCTAssertTrue(
                app.buttons[Self.allow].waitForExistence(timeout: UITestTimeout.step),
                "\(label) did not ask first: \(app.debugDescription)")
            XCTAssertEqual(athlete.bodies(of: "PUT", path).count, sent, "\(label) was sent before it was allowed.")
            app.buttons[Self.allow].tap()
        }
        waitFor(
            app.element(containing: notice), NSPredicate(format: "exists == false"), in: app,
            "\(label) did not close the notice \(notice)")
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
