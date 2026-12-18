// ABOUTME: End-to-end tests of what floats at the foot of home: the Today strip as one control, out of the way of search.
// ABOUTME: The strip reads as one button with its sentence; searching the threads list puts it away until the search ends.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class FootUITests: XCTestCase {
    /// The Today strip in a thread is one button that says its whole sentence: VoiceOver meets no
    /// text or second button inside it, and a tap opens Today.
    @MainActor
    func testTheStripIsOneControl() throws {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(rows: ScriptedPierre.history(pairs: 1), turns: [], issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = launchApp(.athlete)

        // The scripted server holds no day, so the strip says the plan could not be read.
        let title = "Your plan couldn't be loaded."
        let strip = Self.strip(in: app)
        XCTAssertTrue(strip.waitForExistence(timeout: UITestTimeout.launch), "The Today strip never appeared.")
        XCTAssertEqual(strip.label, "Today: \(title) Open Today.", "The strip does not say its whole sentence.")
        XCTAssertEqual(
            strip.descendants(matching: .any).count, 0,
            "The strip holds elements of its own: \(strip.debugDescription)")
        XCTAssertFalse(app.staticTexts[title].exists, "The strip's title is read apart from the strip.")
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).count, 1,
            "Another button reads the strip's title: \(app.debugDescription)")

        strip.tap()
        XCTAssertTrue(
            app.buttons["Week"].firstMatch.waitForExistence(timeout: UITestTimeout.step),
            "The strip did not open Today.")
        app.closeSheet(timeout: UITestTimeout.step)
    }

    /// While the threads list is searched the Today strip is put away, so the field, the keyboard
    /// and the results have the screen; it is back once the search ends.
    @MainActor
    func testSearchingTheListPutsTheStripAway() throws {
        _ = try serveAthlete(home: .rooms)
        let app = launchApp(.athlete)
        XCTAssertTrue(
            app.navigationBars["Threads"].waitForExistence(timeout: UITestTimeout.launch),
            "Home did not list the threads: \(app.debugDescription)")
        let strip = Self.strip(in: app)
        XCTAssertTrue(strip.waitUntilHittable(), "The list has no Today strip: \(app.debugDescription)")

        app.buttons["Search"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: UITestTimeout.step), "The list offers no search field.")
        XCTAssertTrue(
            strip.waitForNonExistence(timeout: UITestTimeout.step), "The strip stayed over the open search field.")
        field.typeText("Gran Fondo")
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", ScriptedAthlete.openedRoom)).firstMatch
                .waitUntilHittable(),
            "The search found nothing: \(app.debugDescription)")
        XCTAssertFalse(strip.exists, "The strip came back over the results.")
        auditScreen("Threads list, search results without the strip", in: app)

        app.buttons["close"].firstMatch.tap()
        XCTAssertTrue(strip.waitUntilHittable(), "The strip did not come back once the search ended.")
    }

    /// The Today strip, by the start of the sentence it says.
    @MainActor
    private static func strip(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
    }
}
