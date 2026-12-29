// ABOUTME: What the athlete-flow UI tests share: the scripted athlete on its server, the English launch, and the waits.
// ABOUTME: Every wait is an expectation on the screen or on the server's log, never a fixed sleep.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// Timeouts the athlete-flow tests share.
enum UITestTimeout {
    /// A cold launch, or a round trip through a system web page (the hosted sign-in, a provider's
    /// authorization), on a loaded CI simulator.
    static let launch: TimeInterval = 60
    /// One step on screen after a tap or a server change.
    static let step: TimeInterval = 15
    /// A notification from its sending to its banner on screen, a push the relay hands to
    /// `xcrun simctl push` or a notice the app posts: a loaded CI simulator can take several steps.
    /// The relay's own limit, `PUSH_RELAY_LIMIT` in scripts/ci/lib.sh, stays under it.
    static let push: TimeInterval = 60
    /// The system's notification prompt, from the tap that asked to its showing: on a CI simulator
    /// the first ask after the app is installed can reach SpringBoard minutes after the tap (77 s,
    /// and over 120 s, in the system log a failed run's result bundle carries).
    static let permission: TimeInterval = 300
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

    /// Opens `link` as a notification's tap or a web page's "open in the app" does.
    @MainActor
    func open(_ link: String) throws {
        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: link)))
    }

    /// Waits until `condition` holds, reading it again as the run loop turns; fails at the caller's line.
    @discardableResult
    func waitUntil(
        _ message: String, timeout: TimeInterval = UITestTimeout.step, file: StaticString = #filePath,
        line: UInt = #line, _ condition: @escaping () -> Bool
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in condition() }, object: nil)
        let met = XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
        XCTAssertTrue(met, message, file: file, line: line)
        return met
    }

    /// Waits until `element` matches `predicate`: a label, value or state the app sets once a read
    /// answers or a tap lands, read again as the run loop turns rather than once, since a single
    /// read can return an empty value for an element already drawn (run 48834128458). On a
    /// timeout, fails at the caller's line with `message`, the element's label and value as read
    /// at the timeout, and `app`'s screen.
    @MainActor
    @discardableResult
    func waitFor(
        _ element: XCUIElement, _ predicate: NSPredicate, in app: XCUIApplication,
        timeout: TimeInterval = UITestTimeout.step, _ message: @autoclosure () -> String,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        guard XCTWaiter.wait(for: [expectation], timeout: timeout) != .completed else {
            return true
        }
        let shown =
            element.exists
            ? "label \"\(element.label)\", value \(String(describing: element.value))" : "not on screen"
        XCTFail("\(message()) (\(shown)) \(app.debugDescription)", file: file, line: line)
        return false
    }
}

@MainActor
extension XCUIApplication {
    /// Pins the interface language and region so labels match the English catalog values.
    private static let englishLaunchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    /// The launch environment entry that keeps the app's log off its standard error.
    ///
    /// XCTest answers each query inside the app and logs every step of it, and xcodebuild launches
    /// the app with this variable on, which mirrors that log to the standard error it reads: hundreds
    /// of MB in one gate part. A runner's xcodebuild falls behind it, the app's main thread blocks
    /// writing in the middle of a query, and the query times out ("Timed out while evaluating UI
    /// query"). Turned off, the log still reaches the simulator's system log, which a failed run's
    /// result bundle carries. The variable is os_log's own and undocumented.
    private static let quietConsole = (name: "OS_ACTIVITY_DT_MODE", value: "NO")

    /// The app in English, not yet launched, with its log kept off its standard error
    /// (``quietConsole``).
    static func english() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += englishLaunchArguments
        app.launchEnvironment[quietConsole.name] = quietConsole.value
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
    ///
    /// Asked whether an element with no frame yet is hittable, XCTest fails the test ("Activation
    /// point invalid") rather than answering no, on the first look of a long wait. The coach's pager
    /// lays the composer out that way for a moment after sign-in, at `{{inf, inf}, {0, 0}}` on the
    /// page off screen (run 50197709215). So the frame is read first, from one snapshot, and
    /// hittability only once the frame is a real one.
    func waitUntilHittable(timeout: TimeInterval = UITestTimeout.step) -> Bool {
        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.isLaidOut && self.isHittable }, object: nil)
        return XCTWaiter.wait(for: [hittable], timeout: timeout) == .completed
    }

    /// Whether the element has a finite, non-empty frame, wherever it lies: whether that is on screen
    /// is `isHittable`'s question. False, never a failure, when the element is not there at all.
    private var isLaidOut: Bool {
        guard let frame = try? snapshot().frame else { return false }
        return frame.minX.isFinite && frame.minY.isFinite && frame.width > 0 && frame.height > 0
    }
}

extension XCUIApplication {
    /// The tab of the athlete's shell labelled `name`: Today, which the app opens on, Plan or Dravr.
    @MainActor
    func athleteTab(_ name: String) -> XCUIElement {
        tabBars.buttons[name].firstMatch
    }

    /// Shows the tab labelled `name`, waiting for the athlete's shell to be up and uncovered.
    @MainActor
    func openTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = athleteTab(name)
        XCTAssertTrue(
            tab.waitUntilHittable(timeout: UITestTimeout.launch),
            "The athlete's shell offers no \(name): \(debugDescription)", file: file, line: line)
        tab.tap()
    }

    /// Whether the athlete's shell comes up and its Dravr tab holds the thread of an athlete with one.
    @MainActor
    func reachesThread() -> Bool {
        let dravr = athleteTab("Dravr")
        guard dravr.waitUntilHittable(timeout: UITestTimeout.launch) else {
            return false
        }
        dravr.tap()
        return composer.waitForExistence(timeout: UITestTimeout.step)
    }

    /// Shows the one thread of an athlete just signed in, once it has loaded.
    @MainActor
    func waitForAthleteHome() {
        XCTAssertTrue(reachesThread(), "The thread never opened: \(debugDescription)")
    }

    /// Opens Settings over the one thread of an athlete just signed in.
    @MainActor
    func openSettingsFromHome() {
        waitForAthleteHome()
        let profile = buttons["Profile and settings"].firstMatch
        XCTAssertTrue(profile.waitUntilHittable(), "Home offers no profile: \(debugDescription)")
        profile.tap()
        XCTAssertTrue(
            navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step),
            "The avatar did not open Settings: \(debugDescription)")
    }

    /// Goes back from the Settings screen `screen` to Settings and closes it, waiting for each.
    @MainActor
    func closeSettings(from screen: String) {
        let back = navigationBars[screen].buttons["BackButton"]
        XCTAssertTrue(back.waitUntilHittable(), "\(screen) offers no way back: \(debugDescription)")
        back.tap()
        let close = navigationBars["Settings"].buttons["Close"]
        XCTAssertTrue(close.waitUntilHittable(), "Settings offer no close: \(debugDescription)")
        close.tap()
        XCTAssertTrue(
            navigationBars["Settings"].waitForNonExistence(timeout: UITestTimeout.step), "Settings stayed open.")
    }
}
