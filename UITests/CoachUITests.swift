// ABOUTME: End-to-end tests of the coach shell: Aujourd'hui's urgent, decisions and check-ins, Athlètes, and the private lane.
// ABOUTME: Also the account with coach access and no group, and the athlete-only account, which see no coach UI.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachUITests: XCTestCase {
    /// Aujourd'hui lists Inès first, then Léa's and Tom's proposals with their evidence, then who
    /// has not answered. Valider sends Léa's call: her row gives way to the confirmation, Tom's stays.
    @MainActor
    func testTodayValidatesAProposal() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        XCTAssertTrue(app.element("Now").waitForExistence(timeout: UITestTimeout.step), "No urgent section.")
        auditScreen("Coach Today", in: app)
        XCTAssertTrue(app.element(containing: "Inès").exists, "The athlete in pain is not listed.")
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.inesReport).exists,
            "Inès's row does not say what she reported: \(app.debugDescription)")
        XCTAssertTrue(app.element(containing: "Your call before").exists, "The decisions carry no deadline.")
        XCTAssertTrue(app.element(containing: "Fatigue : allège un peu").exists, "Léa's evidence is missing.")
        XCTAssertTrue(app.element(containing: "Proposed: 3 × 8 instead of 4 × 8").exists, "Léa's change is missing.")
        XCTAssertTrue(app.element(containing: "your plan stays").exists, "What silence does is not said.")
        let waiting = app.element(containing: "Not yet: Jade, Noah, and Sami")
        app.scroll(app.topList, to: waiting)
        XCTAssertTrue(waiting.exists, "Who has not answered is not listed: \(app.debugDescription)")

        let validate = app.buttons["Valider 3 × 8"]
        app.scroll(app.topList, to: validate, whenAbsent: .towardsStart)
        XCTAssertTrue(validate.waitUntilHittable(), "Léa's Valider is not offered.")
        validate.tap()
        waitUntil("Valider never reached the server.") {
            coach.bodies(of: "POST", "/api/coach/brief/decisions").contains {
                $0.contains(ScriptedCoach.leaID) && $0.contains("\"validate\"")
            }
        }
        XCTAssertTrue(
            app.element(containing: "Léa: validated").waitForExistence(timeout: UITestTimeout.step),
            "The call is not confirmed: \(app.debugDescription)")
        auditScreen("Coach Today, proposal validated", in: app)
        XCTAssertFalse(app.buttons["Valider 3 × 8"].exists, "Léa's proposal stayed after it was decided.")
        XCTAssertTrue(app.buttons["Garder 1 h 15"].exists, "Tom's proposal left with Léa's.")
    }

    /// A digest that cannot be read says so and reads again on Retry.
    @MainActor
    func testTodayThatCannotBeReadOffersRetry() throws {
        let coach = try serveCoach(digest: .unavailable)
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        XCTAssertTrue(
            app.element("Today's check-ins couldn't be loaded.").waitForExistence(timeout: UITestTimeout.launch),
            "The failure is not shown: \(app.debugDescription)")
        XCTAssertTrue(
            app.element("All your athletes").waitForExistence(timeout: UITestTimeout.step),
            "A day that cannot be read takes the roster with it: \(app.debugDescription)")
        auditScreen("Coach Today, failed", in: app)
        let before = coach.count("GET /api/coach/brief/digest")
        app.buttons["Retry"].tap()
        waitUntil("Retry did not read the digest again.") {
            coach.count("GET /api/coach/brief/digest") > before
        }
    }

    /// The roster waits for the day: shown before it, the rows would move down as the day arrived, under
    /// a finger already on its way to one.
    @MainActor
    func testTheRosterWaitsForTheDay() throws {
        let coach = try serveCoach(digest: .held)
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }
        waitUntil("The day was never asked for.") { coach.count("GET /api/coach/brief/digest") > 0 }
        let roster = app.element("All your athletes")
        XCTAssertFalse(roster.waitForExistence(timeout: Self.wayDownSettle), "The roster shows before the day.")
        coach.digestAnswer.open()
        XCTAssertTrue(app.element("Now").waitForExistence(timeout: UITestTimeout.step), "The day never showed.")
        XCTAssertTrue(roster.waitForExistence(timeout: UITestTimeout.step), "The roster never followed the day.")
    }

    /// Léa's room opens from Athlètes, which tells the server the coach opened her, with the
    /// agent's private note under its audience line, and a message sent to the agent alone goes to
    /// the coach's own thread about her, not the room.
    @MainActor
    func testRoomOfOneAthleteSendsPrivately() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        defer { app.navigationBars.buttons["BackButton"].tap() }
        openAthlete(app, "Léa")
        waitUntil("Opening Léa from Athletes was not told to the server.") {
            coach.bodies(of: "POST", "/api/coach/brief/opened").contains { $0.contains(ScriptedCoach.leaID) }
        }
        XCTAssertTrue(
            app.element(containing: "Only you can see this · Léa can't").waitForExistence(timeout: UITestTimeout.step),
            "The private lane carries no audience line: \(app.debugDescription)")
        auditScreen("Léa's room, private lane", in: app)
        XCTAssertTrue(app.element(containing: "Troisième jeudi").exists, "The agent's private note is missing.")
        XCTAssertTrue(app.element(containing: "Fatigue : allège un peu").exists, "Léa's room words are missing.")

        let audience = app.buttons["Group"]
        XCTAssertTrue(audience.waitUntilHittable(), "The composer offers no audience: \(app.debugDescription)")
        audience.tap()
        let onlyAgent = app.buttons["Dravr only"]
        XCTAssertTrue(onlyAgent.waitForExistence(timeout: UITestTimeout.step), "The menu offers no private choice.")
        auditScreen("Composer audience menu", in: app)
        onlyAgent.tap()

        let field = composer(app, label: "Ask Dravr · Léa won't see it")
        XCTAssertTrue(field.waitForExistence(timeout: UITestTimeout.step), "The private prompt is missing.")
        auditScreen("Léa's room, Dravr only audience", in: app)
        field.tap()
        field.typeText("Propose Wednesday threshold")
        auditScreen("Léa's room, composer with keyboard", in: app)
        assertEndHeldOverTheComposer(field, in: app)
        app.buttons["Send"].tap()
        waitUntil("The private message did not reach the coach's own thread.") {
            coach.bodies(of: "POST", "/api/chat/conversations/\(ScriptedCoach.leaWorkThreadID)/messages")
                .contains { $0.contains("Propose Wednesday threshold") }
        }
        XCTAssertEqual(
            coach.count("POST /api/chat/conversations/\(ScriptedCoach.leaRoomID)/messages"), 0,
            "A private message reached the room.")
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.answer).waitForExistence(timeout: UITestTimeout.step),
            "The agent's private answer is not shown.")
        auditScreen("Léa's room, private answer", in: app)
        XCTAssertEqual(coach.refusedMarks, 0, "The room's read marker named a row of the private lane.")
        XCTAssertFalse(
            app.element(containing: "temporarily unavailable").exists, "A refused read marker reads as an outage.")
    }

    /// Léa's words in her room are unread, so her row carries a dot. Opening her room marks it read up
    /// to its newest entry, and back on the roster the server is asked again and the dot is gone.
    @MainActor
    func testTheUnreadDotClearsOnceTheRoomIsRead() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        let row = athleteRow(app, "Léa")
        app.scroll(app.topList, to: row)
        waitFor(
            row, NSPredicate(format: "label CONTAINS 'Unread messages'"), in: app, "Léa's row carries no unread dot.")
        XCTAssertFalse(athleteRow(app, "Tom").label.contains("Unread"), "Tom's row carries a dot with nothing unread.")
        auditScreen("Athletes roster, unread", in: app)

        openAthlete(app, "Léa")
        waitUntil("Reading Léa's room never moved the marker up to its newest entry.") {
            coach.bodies(of: "POST", "/api/chat/conversations/\(ScriptedCoach.leaRoomID)/read")
                .contains { $0.contains(ScriptedCoach.leaEntryIDs[1]) }
        }
        XCTAssertEqual(coach.refusedMarks, 0, "The room's read marker named an entry of another room.")
        let reads = coach.count("GET /api/coach/unread")
        app.navigationBars.buttons["BackButton"].tap()
        waitUntil("Coming back from the room did not ask who is unread again.") {
            coach.count("GET /api/coach/unread") > reads
        }
        waitFor(
            row, NSPredicate(format: "NOT (label CONTAINS 'Unread')"), in: app,
            "Léa's row is still dotted after the room was read; requests: \(coach.requests.suffix(8))")
        auditScreen("Athletes roster", in: app)
    }

    /// An athlete who has not agreed to Dravr's Terms is listed and says so, and opens nothing:
    /// the server refuses every coach read of them (`athlete_owes_terms`).
    @MainActor
    func testAnAthleteWhoOwesTheTermsIsListedAndOpensNothing() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        let line = app.element(containing: "agreed to Dravr")
        app.scroll(app.topList, to: line)
        XCTAssertTrue(
            line.waitForExistence(timeout: UITestTimeout.step),
            "The roster does not say the athlete owes the Terms: \(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Elsa"].exists, "The athlete who owes the Terms is not listed.")
        XCTAssertFalse(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Elsa'")).firstMatch.exists,
            "The athlete who owes the Terms opens like one who shares.")
        auditScreen("Athletes roster, an athlete owing the Terms", in: app)
        XCTAssertFalse(
            coach.requests.contains { $0.contains(ScriptedCoach.elsaID) },
            "The app read the athlete who owes the Terms: \(coach.requests.suffix(8))")
    }

    /// At the largest accessibility text size, the private choice keeps Léa's room inside the
    /// screen: the audience pill wraps over the field instead of widening the composer past it.
    @MainActor
    func testPrivateAudienceHoldsAtTheLargestTextSize() throws {
        _ = try serveCoach()
        let app = launchCoach(arguments: Self.largestText)
        defer { app.signOut(timeout: UITestTimeout.step) }

        defer { app.navigationBars.buttons["BackButton"].tap() }
        openAthlete(app, "Léa")
        let audience = app.buttons["Group"]
        XCTAssertTrue(audience.waitUntilHittable(), "The composer offers no audience: \(app.debugDescription)")
        audience.tap()
        let onlyAgent = app.buttons["Dravr only"]
        XCTAssertTrue(onlyAgent.waitForExistence(timeout: UITestTimeout.step), "The menu offers no private choice.")
        onlyAgent.tap()

        let field = composer(app, label: "Ask Dravr · Léa won't see it")
        XCTAssertTrue(field.waitForExistence(timeout: UITestTimeout.step), "The private prompt is missing.")
        auditScreen("Léa's room, Dravr only audience, largest text", in: app)
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(
            screen.contains(field.frame), "The composer \(field.frame) runs past the screen \(screen).")
        let pill = app.buttons["Dravr only"]
        XCTAssertTrue(screen.contains(pill.frame), "The audience pill \(pill.frame) runs past the screen \(screen).")
        field.tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: UITestTimeout.step), "The keyboard never rose.")
        auditScreen("Léa's room, composer with keyboard, largest text", in: app)
        XCTAssertFalse(
            app.buttons["Latest messages"].waitForExistence(timeout: Self.wayDownSettle),
            "At the largest text size the keyboard left the room's end under the composer.")
        XCTAssertTrue(field.waitUntilHittable(), "The composer cannot be tapped with the keyboard up.")
    }

    /// An athlete with no room of their own opens the coach's thread about them, every line private.
    @MainActor
    func testAthleteWithoutRoomOpensTheCoachThread() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        defer { app.navigationBars.buttons["BackButton"].tap() }
        openAthlete(app, "Tom")
        waitUntil("Tom's thread was never opened.") {
            coach.count("POST /api/chat/athletes/\(ScriptedCoach.tomID)/thread") == 1
        }
        XCTAssertTrue(
            app.element(containing: "Only you can see this · Tom can't").waitForExistence(timeout: UITestTimeout.step),
            "The coach's thread does not say it is private: \(app.debugDescription)")
        auditScreen("Tom's coach thread", in: app)
        XCTAssertTrue(
            composer(app, label: "Ask Dravr · Tom won't see it").exists, "The composer does not say who reads.")
        XCTAssertFalse(app.buttons["Group"].exists, "A thread with no room offers a room audience.")
    }

    /// Inès, in pain, opens from Aujourd'hui, which tells the server the coach opened her.
    @MainActor
    func testUrgentAthleteOpensFromToday() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }

        let ines = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Inès'")).firstMatch
        XCTAssertTrue(ines.waitUntilHittable(), "Inès cannot be opened: \(app.debugDescription)")
        defer { app.navigationBars.buttons["BackButton"].tap() }
        ines.tap()
        waitUntil("Opening Inès was not told to the server.") {
            coach.bodies(of: "POST", "/api/coach/brief/opened").contains { $0.contains(ScriptedCoach.inesID) }
        }
        XCTAssertTrue(
            app.element(containing: "Only you can see this · Inès can't").waitForExistence(timeout: UITestTimeout.step),
            "Inès's thread did not open: \(app.debugDescription)")
    }

    /// An account with coach access and no group to coach gets the athlete's shell.
    @MainActor
    func testCoachAccessWithoutAGroupIsAnAthlete() throws {
        let coach = try serveCoach(access: .noGroup)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        waitUntil("The roster was never asked.", timeout: UITestTimeout.launch) {
            coach.count("GET /api/coach/roster") >= 1
        }
        waitUntil("The athlete's home was never read.") {
            coach.count("GET /api/chat/conversations") >= 1
        }
        app.waitForAthleteHome()
        XCTAssertFalse(app.coachPage("Athletes").exists, "An account that coaches no one has the coach's pages.")
        XCTAssertEqual(coach.count("GET /api/coach/brief/digest"), 0, "The digest was read for a non-coach.")
        app.signOut(timeout: UITestTimeout.step)
    }

    /// An athlete-only account sees no coach UI and sends no coach request.
    @MainActor
    func testAthleteSeesNoCoachUI() throws {
        let athlete = try serveAthlete()
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        app.waitForAthleteHome()
        auditScreen("Athlete home", in: app)
        XCTAssertFalse(app.coachPage("Athletes").exists, "An athlete has the coach's pages.")
        XCTAssertFalse(athlete.requests.contains { $0.contains("/api/coach/") }, "An athlete asked a coach route.")
        app.signOut(timeout: UITestTimeout.step)
    }

    // MARK: - Steps

    /// With the keyboard up, the room's end stays in view over the composer: a room that fit its
    /// screen before the keyboard rose is not taken for one read back, and the draft card's last
    /// control sits wholly above the composer's pieces instead of showing through between them.
    @MainActor
    private func assertEndHeldOverTheComposer(_ field: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        XCTAssertFalse(
            app.buttons["Latest messages"].waitForExistence(timeout: Self.wayDownSettle),
            "The keyboard left the room's end under the composer.", line: line)
        let later = app.buttons["Later"]
        XCTAssertTrue(later.waitUntilHittable(), "The draft card's last control cannot be tapped.", line: line)
        let composerTop = min(field.frame.minY, app.buttons["Dravr only"].frame.minY)
        XCTAssertLessThanOrEqual(
            later.frame.maxY, composerTop + 0.5,
            "The draft card's last control \(later.frame) is under the composer at \(composerTop).", line: line)
    }

    /// How long the way down to the latest messages is given to appear after the keyboard rises,
    /// before its absence counts as the room's end held in view.
    private static let wayDownSettle: TimeInterval = 2

    /// The largest accessibility text size.
    private static let largestText = [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    /// The composer field VoiceOver calls `label`.
    @MainActor
    private func composer(_ app: XCUIApplication, label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "(elementType == %d OR elementType == %d) AND label == %@",
                XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue, label)
        ).firstMatch
    }
}

extension XCTestCase {
    /// Signs the coach in, launched on `page` with `arguments` added, and waits for their pages. The
    /// app keeps the page it showed last, so a run says where it starts; `nil` leaves it to the app.
    @MainActor
    func launchCoach(on page: CoachStart? = .athletes, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launchArguments += arguments + (page.map { ["-coachPage", $0.rawValue] } ?? [])
        app.launch()
        app.signInThroughHostedPage()
        XCTAssertTrue(
            app.coachPage("Athletes").waitForExistence(timeout: UITestTimeout.launch),
            "The coach's pages did not open: \(app.debugDescription)")
        return app
    }

    /// The row of `name` on the roster, under the coach's day.
    @MainActor
    func athleteRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
    }

    /// Opens `name` from the roster.
    @MainActor
    func openAthlete(_ app: XCUIApplication, _ name: String) {
        let row = athleteRow(app, name)
        app.scroll(app.topList, to: row)
        XCTAssertTrue(row.waitUntilHittable(), "\(name) is not on the roster: \(app.debugDescription)")
        row.tap()
    }

    /// Starts the scripted coach on the address the app under test was built with, and stops its
    /// server when the test ends.
    func serveCoach(
        access: ScriptedCoach.Access = .coach, digest: ScriptedCoach.DigestAnswer = .morning,
        publish: ScriptedCoach.PublishAnswer = .lands, noticeOwed: Bool = false,
        training: ScriptedCoach.Training = .init(), ownThread: ScriptedCoach.OwnThread = .listed
    ) throws -> ScriptedCoach {
        let address = try ScriptedAddress(bundle: Bundle(for: CoachUITests.self))
        let coach = ScriptedCoach(
            access: access, digest: digest, publish: publish, noticeOwed: noticeOwed, training: training,
            ownThread: ownThread, issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: coach.answer)
        addTeardownBlock { server.stop() }
        return coach
    }
}

/// The coach's page a run starts on, as the app's own defaults spell it.
enum CoachStart: String {
    case athletes
    case own
}
