// ABOUTME: End-to-end test of a reply's route: the map card, its info button on who draws the map, and the full-screen map.
// ABOUTME: The note on Apple Maps is behind the card's info button and under the full-screen map, never under every card.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class RouteUITests: XCTestCase {
    /// A reply with a route draws a map card that says what it shows, with who draws the map behind
    /// its info button rather than under every card; both come through a return to the foreground
    /// (where a failed map asks again), and a tap on the map opens it full screen, the note under it.
    @MainActor
    func testReplyDrawsItsRouteAndOpensItFullScreen() throws {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "photograveur.route-loop", withExtension: "json"),
            "The captured route is not in the test bundle.")
        let route = try XCTUnwrap(String(bytes: Data(contentsOf: url), encoding: .utf8))
        let app = try launchIntoThread(
            rows: [
                ScriptedPierre.Row(
                    id: "route-q", role: "user", content: "Show me the loop.", createdAt: .now.addingTimeInterval(-120)),
                ScriptedPierre.Row(
                    id: "route-a", role: "assistant", content: "Here is the loop you rode.",
                    createdAt: .now.addingTimeInterval(-60), sceneBlocks: "[\(route)]"),
            ])

        let map = app.element(containing: "Map of the recorded route: Tour du Mont-Royal")
        let note = app.element(containing: "Apple Maps draws this map and receives the area shown")
        let about = app.buttons["About this map"]
        XCTAssertTrue(map.waitForExistence(timeout: UITestTimeout.step), "The reply's route is not on the screen.")
        auditScreen("Thread, reply with a route map", in: app)
        XCTAssertFalse(note.exists, "The card still spells out who draws the map under the route.")
        XCTAssertTrue(map.isHittable && about.isHittable, "The map or its info button is not a control on screen.")
        about.tap()
        XCTAssertTrue(
            note.waitForExistence(timeout: UITestTimeout.step), "The info button does not say who draws the map.")
        auditScreen("Thread, route map's info", in: app)
        app.otherElements["PopoverDismissRegion"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: UITestTimeout.step), "The note stayed once tapped away.")

        // A return to the foreground is when a card whose map failed asks Apple Maps again; the
        // card, its info button and its tap must come through it whatever the map did.
        XCUIDevice.shared.press(.home)
        waitFor(
            app, NSPredicate(format: "state != %d", XCUIApplication.State.runningForeground.rawValue), in: app,
            timeout: UITestTimeout.step, "The app did not leave the foreground.")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: UITestTimeout.step), "The app did not come back.")
        XCTAssertTrue(map.waitForExistence(timeout: UITestTimeout.step), "The route left the screen after the return.")
        XCTAssertTrue(about.exists, "The card lost its info button after the return to the foreground.")
        map.tap()
        let screen = app.navigationBars["Tour du Mont-Royal"]
        XCTAssertTrue(screen.waitForExistence(timeout: UITestTimeout.step), "The map did not open full screen.")
        XCTAssertTrue(note.exists, "The full-screen map does not say who draws it and what they receive.")
        auditScreen("Route map, full screen", in: app)
        screen.buttons.firstMatch.tap()
        XCTAssertTrue(
            screen.waitForNonExistence(timeout: UITestTimeout.step),
            "The full-screen map stayed after its close button.")
    }

    /// Signs in to the athlete's own thread holding `rows`, and waits for its composer.
    @MainActor
    private func launchIntoThread(rows: [ScriptedPierre.Row]) throws -> XCUIApplication {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(rows: rows, turns: [], issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = launchApp(.athlete)
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "The thread never opened.")
        return app
    }
}
