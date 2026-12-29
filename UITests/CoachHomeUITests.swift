// ABOUTME: End-to-end tests of the coach's home: the queue, a proposal decided, « Handled » and its undo, and who is fine.
// ABOUTME: Served by the scripted coach, five of whose athletes have something waiting and two of whom are calm.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachHomeUITests: XCTestCase {
    /// How long something that must not appear is waited for before it counts as absent.
    private static let settle: TimeInterval = 2

    /// The home counts who needs the coach and opens on Inès, in pain. Léa's face shows her proposal with
    /// its evidence and what silence does; Valider sends her call and confirms it, and Tom's still waits.
    @MainActor
    func testTodayValidatesAProposal() throws {
        let coach = try serveCoach()
        let app = launchCoach()

        XCTAssertTrue(
            app.staticTexts[ScriptedCoach.queueTitle].waitForExistence(timeout: UITestTimeout.step),
            "The home does not count who needs the coach: \(app.debugDescription)")
        auditScreen("Coach Today", in: app)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ScriptedCoach.inesReport)).firstMatch
                .exists,
            "The home does not open on what Inès reported: \(app.debugDescription)")

        chooseAthlete(app, "Léa")
        XCTAssertTrue(
            app.element(containing: "Fatigue : allège un peu").waitForExistence(timeout: UITestTimeout.step),
            "Léa's evidence is missing.")
        XCTAssertTrue(app.element(containing: "Proposed: 3 × 8 instead of 4 × 8").exists, "Léa's change is missing.")
        XCTAssertTrue(app.element(containing: "your plan stays").exists, "What silence does is not said.")
        auditScreen("Coach Today, a proposal", in: app)

        let validate = app.buttons["Valider 3 × 8"]
        app.scroll(app.topList, to: validate)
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
        XCTAssertFalse(app.buttons["Valider 3 × 8"].exists, "Léa's proposal stayed after it was decided.")
        chooseAthlete(app, "Tom")
        XCTAssertTrue(
            app.buttons["Garder 1 h 15"].waitForExistence(timeout: UITestTimeout.step),
            "Tom's proposal left with Léa's.")

        let waiting = app.element(containing: "Not yet: Jade, Noah, and Sami")
        app.scroll(app.topList, to: waiting)
        XCTAssertTrue(waiting.exists, "Who has not answered is not listed: \(app.debugDescription)")
    }

    /// « Handled » on Jade sends each of her reasons, the count drops, and Undo puts her back.
    @MainActor
    func testHandledTakesAnAthleteOutAndUndoPutsThemBack() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        chooseAthlete(app, "Jade")
        let handled = app.buttons["Handled"]
        app.scroll(app.topList, to: handled)
        XCTAssertTrue(handled.waitUntilHittable(), "Jade cannot be marked handled: \(app.debugDescription)")
        handled.tap()
        XCTAssertTrue(
            app.staticTexts["4 need you"].waitForExistence(timeout: UITestTimeout.step),
            "Jade still counts after she was handled: \(app.debugDescription)")
        XCTAssertTrue(
            coach.bodies(of: "POST", "/api/coach/attention/dismiss").allSatisfy { $0.contains(ScriptedCoach.jadeID) },
            "A reason of another athlete was handled.")
        let moved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Jade, Doing fine'")).firstMatch
        XCTAssertTrue(moved.exists, "Jade's face does not say she is fine: \(app.debugDescription)")
        XCTAssertFalse(moved.isSelected, "Jade's face stayed selected after the queue moved on.")
        auditScreen("Coach Today, an athlete handled", in: app)

        let undo = app.buttons["Undo"]
        app.scroll(app.topList, to: undo, whenAbsent: .towardsStart)
        undo.tap()
        XCTAssertTrue(
            app.staticTexts[ScriptedCoach.queueTitle].waitForExistence(timeout: UITestTimeout.step),
            "Undo did not put Jade back: \(app.debugDescription)")
        XCTAssertEqual(
            coach.count("POST /api/coach/attention/restore"), coach.count("POST /api/coach/attention/dismiss"),
            "Undo did not restore every reason.")
    }

    /// An athlete nothing waits on is under « Doing fine » with their form, and their row opens their room.
    @MainActor
    func testACalmAthleteIsListedAndOpens() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Noah, Form: '")).firstMatch
        app.scroll(app.topList, to: row)
        XCTAssertTrue(row.waitUntilHittable(), "Noah is not listed with their form: \(app.debugDescription)")
        auditScreen("Coach Today, doing fine", in: app)
        row.tap()
        defer { app.navigationBars.buttons["BackButton"].tap() }
        waitUntil("Opening Noah was not told to the server.") {
            coach.bodies(of: "POST", "/api/coach/brief/opened").contains { $0.contains("0a102") }
        }
    }

    /// At the largest text size the card and the lists stack, and nothing is cut.
    @MainActor
    func testTheHomeHoldsAtTheLargestTextSize() throws {
        _ = try serveCoach()
        let app = launchCoach(arguments: CoachUITests.largestText)
        XCTAssertTrue(
            app.staticTexts[ScriptedCoach.queueTitle].waitForExistence(timeout: UITestTimeout.step),
            "The home never counted who needs the coach.")
        auditScreen("Coach Today, largest text", in: app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Noah, Form: '")).firstMatch
        app.scroll(app.topList, to: row)
        auditScreen("Coach Today, doing fine, largest text", in: app)
    }

    /// A digest that cannot be read says so and reads again on Retry.
    @MainActor
    func testTodayThatCannotBeReadOffersRetry() throws {
        let coach = try serveCoach(digest: .unavailable)
        let app = launchCoach()

        XCTAssertTrue(
            app.element("Today's check-ins couldn't be loaded.").waitForExistence(timeout: UITestTimeout.launch),
            "The failure is not shown: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(containing: "Doing fine").waitForExistence(timeout: UITestTimeout.step),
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
        waitUntil("The day was never asked for.") { coach.count("GET /api/coach/brief/digest") > 0 }
        let roster = app.element(containing: "Doing fine")
        XCTAssertFalse(roster.waitForExistence(timeout: Self.settle), "The roster shows before the day.")
        coach.digestAnswer.open()
        XCTAssertTrue(
            app.staticTexts[ScriptedCoach.queueTitle].waitForExistence(timeout: UITestTimeout.step),
            "The day never showed.")
        XCTAssertTrue(roster.waitForExistence(timeout: UITestTimeout.step), "The roster never followed the day.")
    }

    /// An athlete who has not agreed to Dravr's Terms is listed and says so, and opens nothing:
    /// the server refuses every coach read of them (`athlete_owes_terms`).
    @MainActor
    func testAnAthleteWhoOwesTheTermsIsListedAndOpensNothing() throws {
        let coach = try serveCoach()
        let app = launchCoach()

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

    /// Inès, in pain, opens from Aujourd'hui, which tells the server the coach opened her.
    @MainActor
    func testUrgentAthleteOpensFromToday() throws {
        let coach = try serveCoach()
        let app = launchCoach()

        let ines = app.buttons["Open Inès's room"]
        app.scroll(app.topList, to: ines)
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
}
