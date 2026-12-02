// ABOUTME: What the athlete-flow UI tests share: the scripted athlete on its server, the English launch, and the waits.
// ABOUTME: Every wait is an expectation on the screen or on the server's log, never a fixed sleep.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// Timeouts the athlete-flow tests share.
enum UITestTimeout {
    /// A cold launch and a sign-in on a loaded CI simulator.
    static let launch: TimeInterval = 60
    /// One step on screen after a tap or a server change.
    static let step: TimeInterval = 15
}

extension XCTestCase {
    /// Starts the scripted athlete on the address the app under test was built with, and stops
    /// its server when the test ends.
    func serveAthlete(
        standing: ScriptedAthlete.Standing = .active, home: ScriptedAthlete.HomeAnswer = .personalThread
    ) throws -> ScriptedAthlete {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let athlete = ScriptedAthlete(standing: standing, home: home, issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: athlete.answer)
        addTeardownBlock { server.stop() }
        return athlete
    }

    /// Waits until `condition` holds, reading it again as the run loop turns.
    @discardableResult
    func waitUntil(
        _ message: String, timeout: TimeInterval = UITestTimeout.step, _ condition: @escaping () -> Bool
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in condition() }, object: nil)
        let met = XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
        XCTAssertTrue(met, message)
        return met
    }
}

@MainActor
extension XCUIApplication {
    /// Pins the interface language and region so labels match the English catalog values.
    static let englishLaunchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    /// The app in English, not yet launched.
    static func english() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += englishLaunchArguments
        return app
    }

    /// The element VoiceOver reads as `label`, whatever kind of element draws it.
    func element(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The first element whose label contains `text`.
    func element(containing text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// The composer of the thread on screen.
    var composer: XCUIElement {
        descendants(matching: .any).matching(
            NSPredicate(
                format: "(elementType == %d OR elementType == %d) AND label BEGINSWITH 'Message to'",
                XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)
        ).firstMatch
    }

    /// Signs in from the sign-in screen through the hosted page the scripted server answers.
    func signInThroughHostedPage(button: String = "Sign in") {
        let signIn = buttons[button]
        XCTAssertTrue(signIn.waitForExistence(timeout: UITestTimeout.launch), "The app never offered \"\(button)\".")
        signIn.tap()
    }

    /// Sends the app to the background and brings it back, as a person leaving and returning does:
    /// the app reads its session and home again.
    func leaveAndReturn() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(wait(for: .runningBackground, timeout: UITestTimeout.step), "The app never left the screen.")
        activate()
        XCTAssertTrue(wait(for: .runningForeground, timeout: UITestTimeout.step), "The app never came back.")
    }
}

@MainActor
extension XCUIElement {
    /// Waits until the element can be tapped where it is drawn: on screen and not covered.
    func waitUntilHittable(timeout: TimeInterval = UITestTimeout.step) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: self)
        return XCTWaiter.wait(for: [hittable], timeout: timeout) == .completed
    }

    /// Drags `scroller` until the element sits wholly in the clear area between `bar` and `floor`,
    /// or gives up after `attempts` drags. `isHittable` alone is not enough: content scrolls under
    /// a bar, and an element there counts as hittable while a tap at its centre lands on the bar
    /// (the check-in sheet at the largest text size once stopped with "Strong" at y 41, under a
    /// bar ending at 132). An element above the clear area, or not in the element tree yet (a lazy
    /// transcript builds earlier rows only once they come near), brings earlier content down; any
    /// other element, below the clear area or covered, brings later content up. Each drag is held
    /// before it lifts, so the content moves by the drag alone and never flings the element past
    /// the clear area.
    func scrollIntoClearArea(
        of scroller: XCUIElement, below bar: XCUIElement, above floor: XCUIElement? = nil, attempts: Int = 8
    ) {
        for _ in 0..<attempts {
            let top = bar.frame.maxY
            let bottom = floor.map { $0.frame.minY } ?? .greatestFiniteMagnitude
            if isHittable, frame.minY >= top, frame.maxY <= bottom {
                return
            }
            let earlier = !exists || frame.minY < top
            let start = scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: earlier ? 0.3 : 0.6))
            let end = scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: earlier ? 0.6 : 0.3))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }
}
