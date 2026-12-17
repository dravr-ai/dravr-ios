// ABOUTME: End-to-end tests of a coach's « I train too » setting: what it sends, the health check it opens, and what is left when it is put off.
// ABOUTME: Served by the scripted coach, whose training and health check change as the app writes them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachTrainingUITests: XCTestCase {
    private static let setting = "I train too"
    private static let healthCheck = "A quick health check"
    private static let trainsRoute = "/api/me/trains"
    private static let healthRoute = "/api/me/parq"

    /// A coach who joined by an invitation is recorded as not training. Turning the setting on
    /// tells the server, and opens the health check nobody asked them. A yes says what it changes,
    /// nothing is sent before each question has an answer, and once sent the check is not offered
    /// again.
    @MainActor
    func testAnInvitedCoachSaysTheyTrainAndAnswersTheHealthCheck() throws {
        let coach = try serveCoach(training: ScriptedCoach.invited)
        let app = openSettings()
        defer { leave(app) }
        let setting = setting(in: app)
        XCTAssertEqual(setting.value as? String, "0", "An invited coach reads as training.")
        XCTAssertFalse(app.buttons[Self.healthCheck].exists, "A coach who does not train is asked for a health check.")
        auditScreen("Settings, coach who does not train", in: app)

        flip(setting)
        let sheet = app.navigationBars[Self.healthCheck]
        XCTAssertTrue(
            sheet.waitForExistence(timeout: UITestTimeout.step), "No health check opened: \(app.debugDescription)")
        XCTAssertEqual(coach.bodies(of: "PUT", Self.trainsRoute), [#"{"trains":true}"#])
        for question in ScriptedCoach.healthQuestions {
            XCTAssertTrue(
                app.staticTexts[question.text].waitForExistence(timeout: UITestTimeout.step),
                "\(question.id) is not asked: \(app.debugDescription)")
        }
        auditScreen("Health check, questions", in: app)

        app.buttons["Some apply"].tap()
        let incomplete = app.buttons["Answer all to continue"]
        XCTAssertTrue(incomplete.waitForExistence(timeout: UITestTimeout.step), "The answers did not open.")
        XCTAssertFalse(incomplete.isEnabled, "The check can be sent before its questions are answered.")
        app.buttons["No"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "Yes")).element(boundBy: 1).tap()
        XCTAssertTrue(
            app.element(containing: "Noted: your agent will take it into account").waitForExistence(
                timeout: UITestTimeout.step), "A yes does not say what it changes: \(app.debugDescription)")
        auditScreen("Health check, a yes", in: app)
        app.buttons["Continue"].tap()

        XCTAssertTrue(sheet.waitForNonExistence(timeout: UITestTimeout.step), "The health check stayed once sent.")
        let sent = try XCTUnwrap(coach.bodies(of: "POST", Self.healthRoute).last)
        let answers = try XCTUnwrap(
            (JSONSerialization.jsonObject(with: Data(sent.utf8)) as? [String: Any])?["answers"] as? [[String: Any]])
        XCTAssertEqual(answers.compactMap { $0["yes"] as? Bool }, [false, true], "Other answers were sent: \(sent)")
        waitFor(
            self.setting(in: app), NSPredicate(format: "value == %@", "1"), in: app, "The setting did not stay on.")
        XCTAssertTrue(
            app.buttons[Self.healthCheck].waitForNonExistence(timeout: UITestTimeout.step),
            "A completed health check is still offered: \(app.debugDescription)")
    }

    /// Closing the health check puts it off: the setting stays on and Settings offers the check,
    /// which « None of these apply » answers in one tap. Turning the setting off takes the offer away.
    @MainActor
    func testAHealthCheckPutOffStaysOfferedInSettings() throws {
        let coach = try serveCoach(training: ScriptedCoach.invited)
        let app = openSettings()
        defer { leave(app) }
        flip(setting(in: app))
        let sheet = app.navigationBars[Self.healthCheck]
        XCTAssertTrue(sheet.waitForExistence(timeout: UITestTimeout.step), "No health check opened.")
        sheet.buttons["Close"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: UITestTimeout.step), "The health check stayed.")
        XCTAssertEqual(coach.count("POST \(Self.healthRoute)"), 0, "Closing the check sent answers.")

        let offer = app.buttons[Self.healthCheck]
        XCTAssertTrue(offer.waitUntilHittable(), "The check put off is not offered: \(app.debugDescription)")
        auditScreen("Settings, coach who owes the health check", in: app)
        flip(setting(in: app))
        XCTAssertTrue(
            offer.waitForNonExistence(timeout: UITestTimeout.step), "A coach who does not train still owes the check.")
        XCTAssertEqual(
            coach.bodies(of: "PUT", Self.trainsRoute), [#"{"trains":true}"#, #"{"trains":false}"#])

        flip(setting(in: app))
        let none = app.buttons["None of these apply"]
        XCTAssertTrue(none.waitUntilHittable(), "The check did not open again: \(app.debugDescription)")
        none.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: UITestTimeout.step), "The health check stayed once sent.")
        XCTAssertEqual(coach.count("POST \(Self.healthRoute)"), 1)
        XCTAssertEqual(coach.bodies(of: "PUT", "/api/me/onboarding/steps/parq"), [#"{"status":"complete"}"#])
    }

    /// An athlete has no such setting: once Settings has read the account, only a coach is asked.
    @MainActor
    func testAnAthleteIsNotAskedWhetherTheyTrain() throws {
        let athlete = try serveAthlete()
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        app.openSettingsFromHome()
        defer { leave(app) }
        waitUntil("Settings never read the account.") {
            athlete.requests.contains("GET /api/me/onboarding-status")
        }
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", ScriptedAthlete.coachName)).firstMatch
                .waitForExistence(timeout: UITestTimeout.step), "Settings did not load: \(app.debugDescription)")
        XCTAssertFalse(
            app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", Self.setting)).firstMatch.exists,
            "An athlete is asked whether they train too.")
    }

    @MainActor
    private func openSettings() -> XCUIApplication {
        let app = launchCoach()
        let profile = app.buttons["Profile and settings"].firstMatch
        XCTAssertTrue(profile.waitUntilHittable(), "Aujourd'hui offers no profile: \(app.debugDescription)")
        profile.tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step), "Settings never opened.")
        return app
    }

    /// The setting's switch, found by the start of its label, which its hint follows.
    @MainActor
    private func setting(in app: XCUIApplication) -> XCUIElement {
        let row = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", Self.setting)).firstMatch
        XCTAssertTrue(
            row.waitForExistence(timeout: UITestTimeout.step), "Settings has no setting: \(app.debugDescription)")
        return row
    }

    /// Flips a switch from its control, drawn at the row's trailing edge.
    @MainActor
    private func flip(_ row: XCUIElement) {
        let control = row.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
    }

    @MainActor
    private func leave(_ app: XCUIApplication) {
        app.closeSheet(timeout: UITestTimeout.step)
        app.signOut(timeout: UITestTimeout.step)
    }
}
