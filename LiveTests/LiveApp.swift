// ABOUTME: Drives the app and the hosted sign-in page against the live stack: launch signed out, sign in, find what is drawn.
// ABOUTME: The page is the server's own HTML in the system's authentication browser, typed into as a person would.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// How long the live suite waits, and on what.
enum LiveTiming {
    /// A cold launch, or a sign-in against a debug server on a loaded Mac.
    static let launch: TimeInterval = 90
    /// One screen settling after a tap: a sheet, a pushed screen, a list read from the server.
    static let step: TimeInterval = 30
    /// A system prompt that may or may not be shown (the authentication browser's consent, the
    /// keychain's offer to save a password): looked for this long, never required.
    static let optionalPrompt: TimeInterval = 4
    /// A turn a model answers: a debug server, tool calls and the model's own latency.
    static let turn: TimeInterval = 240
}

extension XCUIApplication {
    /// os_log's undocumented switch that mirrors the app's log to the standard error xcodebuild
    /// reads, turned off for the reason the UI tests' `quietConsole` (UITests/UITestSupport.swift)
    /// gives: the two test targets share no source file.
    private static let quietConsole = (name: "OS_ACTIVITY_DT_MODE", value: "NO")

    /// The app under test in English, as the assertions read the English catalog values, with its
    /// log kept off its standard error (``quietConsole``).
    @MainActor
    static func live() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment[quietConsole.name] = quietConsole.value
        return app
    }

    /// Launches the app and returns once it offers to sign in. A session a failed earlier test
    /// left in the Keychain is ended first, so every test starts from the same screen.
    @MainActor
    func launchSignedOut() {
        launch()
        let signIn = buttons["Sign in"]
        let profile = buttons["Profile and settings"]
        let deadline = Date.now.addingTimeInterval(LiveTiming.launch)
        while Date.now < deadline, !signIn.exists, !profile.exists {
            _ = signIn.waitForExistence(timeout: 1)
        }
        if profile.exists {
            signOut(timeout: LiveTiming.step)
        }
        XCTAssertTrue(signIn.waitForExistence(timeout: LiveTiming.launch), "The app never offered to sign in.")
    }

    /// Taps Sign in and returns once the server's page shows its email field. What it returns is
    /// the app itself: the system's authentication browser draws the page in a view of the app's
    /// own window, and the app's tree carries it (`webViews`), so the page is driven through the
    /// app and never through the browser's process (`awaitReachable` says why).
    @MainActor
    func openHostedPage() -> XCUIApplication {
        buttons["Sign in"].tap()
        // The system asks once whether the app may use the server to sign in, when it asks at all.
        let consent = Self.springboard.buttons["Continue"]
        if consent.waitForExistence(timeout: LiveTiming.optionalPrompt) {
            consent.tap()
        }
        XCTAssertTrue(
            webViews.textFields["Email"].waitForExistence(timeout: LiveTiming.launch),
            "The hosted sign-in page never showed its email field.")
        return self
    }

    /// Signs `account` in through the hosted page and waits until the signed-in shell is up.
    @MainActor
    func signIn(as account: LiveAccount) {
        let page = openHostedPage()
        page.submitSignIn(email: account.email, password: account.password)
        // The keychain's offer to save the password, when it is made, comes from the browser, which
        // closes with it, or from the system over the app, where it stays until answered. Only the
        // second is answered, by where it is drawn: it slides away by itself as often as not, and
        // an element tapped after it went fails the test.
        let profile = buttons["Profile and settings"]
        let savePassword = Self.springboard.buttons["Not Now"]
        let deadline = Date.now.addingTimeInterval(LiveTiming.launch)
        var settled = Date.distantFuture
        while Date.now < min(deadline, settled) {
            if savePassword.exists, savePassword.isHittable {
                savePassword.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            if profile.exists, settled == .distantFuture {
                settled = Date.now.addingTimeInterval(LiveTiming.optionalPrompt)
            }
            _ = savePassword.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(
            profile.exists,
            "Signing in as \(account.email) never reached the signed-in shell; the app shows: \(debugDescription)")
    }

    /// Types `email` and `password` into the hosted page and submits it with the form's button.
    @MainActor
    func submitSignIn(email: String, password: String) {
        replaceText(of: webViews.textFields["Email"], with: email)
        replaceText(of: webViews.secureTextFields["Password"], with: password)
        putKeyboardAway()
        // The page's button, not the app's own Sign in under the sheet.
        let submit = webViews.buttons["Sign in"].firstMatch
        XCTAssertTrue(submit.waitForExistence(timeout: LiveTiming.step), "The hosted page has no Sign in button.")
        XCTAssertTrue(
            awaitReachable(submit, timeout: LiveTiming.step),
            "The hosted page's Sign in button never answered accessibility; the app shows: \(debugDescription)")
        submit.tap()
    }

    /// Whether `element` of the hosted page can take a tap, waited for up to `timeout`: a fresh
    /// query resolves it twice in a row. When it does not resolve, the app is activated once, which
    /// is what brings the page's accessibility back, and the queries go on until `timeout`.
    ///
    /// Live run 46428225085 failed inside a tap on the page's email field, made through the
    /// authentication browser's process (`com.apple.SafariViewService`): XCTest activated that
    /// process before the tap ("Open com.apple.SafariViewService"), and the page's web content
    /// process stopped answering ("Ignoring failure to get hierarchy for remote element in process
    /// 57879 (Error getting main window kAXErrorServerNotFound)", three times), so the tap ended
    /// the test with "No matches found for Descendants matching type TextField" and nothing to
    /// retry. On a simulator, activating that process before a tap reproduces it every time and
    /// for good: the page answered nothing for the next 30 s, three runs of three. Activating the
    /// app afterwards brings it back: the field resolves, takes the tap and the typing, with no
    /// `kAXErrorServerNotFound` at all. So the page is driven through the app, which XCTest
    /// activates, if ever, instead of the browser, and this wait activates the app when the page
    /// stops answering. The answer is false when the element never resolves, and the caller fails
    /// on it: an element the page does not have is never waited into a pass.
    @MainActor
    func awaitReachable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        var answered = 0
        var activated = false
        while Date.now < deadline {
            if element.exists {
                answered += 1
                if answered == Self.answersBeforeTap {
                    return true
                }
                // A pause before the next query, cut short when the element goes.
                _ = element.waitForNonExistence(timeout: Self.reachablePoll)
            } else {
                answered = 0
                if !activated {
                    activated = true
                    activate()
                }
                _ = element.waitForExistence(timeout: Self.reachablePoll)
            }
        }
        return false
    }

    /// How many fresh queries in a row must resolve an element of the page before it is tapped:
    /// one could be the last answer of a web process about to stop answering.
    private static let answersBeforeTap = 2

    /// The pause between two of those queries.
    private static let reachablePoll: TimeInterval = 0.5

    /// Types `text` into `field` in place of whatever it holds, then reads the field back. On the
    /// hosted runner the page has dropped keys typed into it (an email typed whole arrived as
    /// "planathlete@p.dev"), so a field that does not hold what was typed is cleared and typed
    /// again, `typingAttempts` times at most; a field still wrong after that fails the test. A
    /// password field never reads back what it holds, so it is typed once and not checked.
    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        XCTAssertTrue(
            awaitReachable(field, timeout: LiveTiming.step),
            "The hosted page has no \(field) to type into; the app shows: \(debugDescription)")
        let erase = String(repeating: XCUIKeyboardKey.delete.rawValue, count: Self.eraseCount)
        for _ in 1...Self.typingAttempts {
            // The keyboard of the field before covers the one below it: put it away, so the tap
            // lands on the field and not on a key.
            putKeyboardAway()
            XCTAssertTrue(
                awaitReachable(field, timeout: LiveTiming.step),
                "The hosted page's \(field) never answered accessibility; the app shows: \(debugDescription)")
            // A tap at the trailing edge puts the caret after whatever the page prefilled.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
            // Keys typed before the keyboard is up are lost.
            XCTAssertTrue(
                Self.authenticationBrowser.keyboards.firstMatch.waitForExistence(timeout: LiveTiming.step),
                "No keyboard came up for \(field).")
            typeText(erase)
            typeText(text)
            if Self.holds(field, text) {
                return
            }
        }
        XCTFail(
            "\(field) does not hold what was typed after \(Self.typingAttempts) attempts; it holds \(field.value ?? "nothing")."
        )
    }

    /// Whether `field` reads back as `text`; a password field, which never reads back what it
    /// holds, always does.
    @MainActor
    private static func holds(_ field: XCUIElement, _ text: String) -> Bool {
        field.elementType == .secureTextField || field.value as? String == text
    }

    /// How many times a field is cleared and typed into before a value it does not hold fails.
    private static let typingAttempts = 3

    /// Puts the keyboard away with the form's Done, when both are up. Both are drawn by the
    /// authentication browser and only its tree has them, so they are read there, and Done is
    /// tapped through the app at the point the browser reports: a tap made through the browser is
    /// what can make XCTest activate it (`awaitReachable`).
    @MainActor
    private func putKeyboardAway() {
        let browser = Self.authenticationBrowser
        let keyboard = browser.keyboards.firstMatch
        let done = browser.buttons["Done"].firstMatch
        if keyboard.exists, done.exists {
            let frame = done.frame
            coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
            _ = keyboard.waitForNonExistence(timeout: LiveTiming.step)
        }
    }

    /// More deletions than any prefilled value the page carries.
    private static let eraseCount = 64

    /// The home screen.
    @MainActor
    static var springboard: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    /// The system process the authentication session draws its own chrome and the keyboard in.
    /// Only read, never tapped or typed into: an interaction made through it can make XCTest
    /// activate it, after which the page stops answering (`awaitReachable`).
    @MainActor
    static var authenticationBrowser: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.SafariViewService")
    }

    /// The element VoiceOver reads as `label`, whatever kind of element draws it.
    @MainActor
    func element(labelled label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The first element whose label contains `text`.
    @MainActor
    func element(containing text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// The agent's rows of the thread whose line, after the agent's name, matches `line` (a regular
    /// expression). In the reader's own thread the agent speaks as the product, with no role:
    /// "Dravr, 08:04, Hi!" for a reply, "Dravr, Thinking" for one still running. In a room it goes
    /// by its title and its role: "Club Agent, agent, 08:04, Hi!".
    @MainActor
    func agentRows(matching line: String) -> XCUIElementQuery {
        descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", "^(\(Self.productName)|[^,]+, agent), " + line))
    }

    /// The product's name, which the agent of the reader's own thread speaks as.
    private static let productName = "Dravr"

    /// Shows the tab of the athlete's shell labelled `name`: Today, which the app opens on, Plan or
    /// Dravr. A coach's shell has none.
    @MainActor
    func openTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabBars.buttons[name].firstMatch
        XCTAssertTrue(
            tab.waitForExistence(timeout: LiveTiming.launch),
            "The shell offers no \(name); the app shows: \(debugDescription)", file: file, line: line)
        tab.tap()
    }

    /// The thread's composer, whichever agent it addresses.
    @MainActor
    var composer: XCUIElement {
        descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "(elementType == %d OR elementType == %d) AND label BEGINSWITH %@",
                    XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue,
                    "Message to ")
            )
            .firstMatch
    }

    /// Opens the thread titled `title` when home is the list of threads, and does nothing when home
    /// is one thread, which is then that thread. A coached member's home is the list once home has
    /// opened their room beside their personal thread.
    @MainActor
    func openFromList(_ title: String) {
        openTab("Dravr")
        let threads = navigationBars["Threads"]
        let field = composer
        let settled = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in threads.exists || field.exists }, object: nil)
        _ = XCTWaiter.wait(for: [settled], timeout: LiveTiming.launch)
        guard threads.exists else {
            return
        }
        // In the list's cells, since the Dravr tab goes by the name of the athlete's own thread.
        let row = cells.buttons
            .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title), ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: LiveTiming.step), "The list has no row for \(title).")
        row.tap()
    }

    /// The most screens `endLiveTest` steps back through to reach the avatar.
    private static let backSteps = 3

    /// Closes the sheet on top with its system close or done button, then ends the session, so
    /// the next test starts signed out.
    @MainActor
    func endLiveTest() {
        if keyboards.firstMatch.exists {
            swipeDown()
        }
        for name in ["Done", "Close"] where buttons[name].firstMatch.exists {
            buttons[name].firstMatch.tap()
        }
        // A thread pushed from the list hides the avatar: back to the list, where it is.
        let back = navigationBars.buttons["BackButton"]
        for _ in 0..<Self.backSteps where !buttons["Profile and settings"].exists && back.exists {
            back.tap()
        }
        signOut(timeout: LiveTiming.step)
    }
}
