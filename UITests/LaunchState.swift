// ABOUTME: Launches the app in the state a UI test starts from: signed out, or signed in as an athlete or a coach.
// ABOUTME: Measures once per run whether the build keeps a session; only a build that does signs out after each test.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// The state a UI test starts from.
enum StartState: Equatable {
    /// The sign-in screen: the tests of signing in itself, and of what a signed-out app does.
    case signedOut
    /// Signed in on an athlete's account, on whatever screen the test's server makes of it.
    case athlete
    /// Signed in on a coach's account, on whatever screen the test's server makes of it.
    case coach
}

/// Whether the build under test keeps its session across launches, measured by the first launch of
/// the run that signs in; `nil` until then.
///
/// A signed build keeps its session in the Keychain. The unsigned build the gate and CI test has no
/// Keychain to keep it in, so there every launch lands on sign-in, and a sign-out at the end of a
/// test is a trip through Settings that changes nothing. Only a build that keeps its session signs
/// out after each test: a session kept into the next test would belong to the last test's account,
/// and ending it at that launch would reach the next test's server, which counts its logouts.
@MainActor
private enum SessionPersistence {
    static var kept: Bool?
}

/// The first screen of a launch: the sign-in screen, or a screen of a signed-in account.
private enum FirstScreen {
    case signIn
    case signedIn
}

extension XCTestCase {
    /// Launches the app with `arguments` and `environment` added and brings it to `start`, from
    /// whatever an earlier run left. In a build that keeps its session, the test signs out when it
    /// ends, so the next one starts on sign-in.
    @MainActor
    func launchApp(
        _ start: StartState, arguments: [String] = [], environment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication.english()
        app.launchArguments += arguments
        app.launchEnvironment.merge(environment) { _, asked in asked }
        app.launch()
        app.reach(start, keepingSession: false)
        if start != .signedOut, SessionPersistence.kept == nil {
            app.measureSessionPersistence()
        }
        addTeardownBlock { @MainActor in
            if SessionPersistence.kept != false {
                app.signOutWhereverLeft()
            }
        }
        return app
    }
}

extension XCUIApplication {
    /// Launches the app again within a test and brings it to `start`, keeping the session this test
    /// signed in when the build keeps it.
    @MainActor
    func launch(as start: StartState) {
        launch()
        reach(start)
    }

    /// Brings the app that has just opened to `start`. A session the app kept stays when
    /// `keepingSession` (a relaunch within the test that signed it in) and `start` is an account;
    /// otherwise the app signs out first. It signs in through the hosted page when `start` is an
    /// account and the app is on sign-in. Returns once the app is on a screen of `start`: the
    /// sign-in screen, or any screen of the account, since the test waits for its own.
    @MainActor
    func reach(_ start: StartState, keepingSession: Bool = true) {
        if firstScreen() == .signedIn, !keepingSession || start == .signedOut {
            signOutFromAnyScreen()
        }
        if start != .signedOut, buttons["Sign in"].exists {
            signInThroughHostedPage()
        }
    }

    /// Launches the app again once, just signed in, and records whether the session survived. A
    /// sign-in that never reached an account measures nothing: the next signed-in launch measures.
    @MainActor
    fileprivate func measureSessionPersistence() {
        guard firstScreenPastSignIn() else {
            return
        }
        terminate()
        launch()
        let kept = firstScreen() == .signedIn
        SessionPersistence.kept = kept
        if !kept {
            signInThroughHostedPage()
        }
    }

    /// The labels of the buttons a launch can land on: sign-in's, the avatar of a signed-in shell,
    /// and the sign-out every standing screen (the legal gate, pending, suspended) offers.
    private static let firstScreenButtons = ["Sign in", "Profile and settings", "Sign Out"]

    /// Waits for the first screen past the wordmark, and says which kind it is.
    @MainActor
    private func firstScreen() -> FirstScreen {
        let first = buttons.matching(NSPredicate(format: "label IN %@", Self.firstScreenButtons)).firstMatch
        guard first.waitForExistence(timeout: UITestTimeout.launch) else {
            XCTFail("The launch reached no sign-in and no account: \(debugDescription)")
            return .signIn
        }
        return first.label == "Sign in" ? .signIn : .signedIn
    }

    /// Waits until the hosted sign-in has handed back to an account's screen, so a relaunch measures
    /// a stored session and not one still being written.
    @MainActor
    private func firstScreenPastSignIn() -> Bool {
        let account = buttons.matching(
            NSPredicate(format: "label IN %@", ["Profile and settings", "Sign Out"])
        ).firstMatch
        return account.waitForExistence(timeout: UITestTimeout.launch)
    }

    /// Ends the session a test leaves, from wherever the test left the app: a screen pushed inside a
    /// sheet, the keyboard up, the app in the background behind Safari. An app in front on sign-in
    /// holds none; otherwise the app is launched again, onto its root, and signs out from there.
    @MainActor
    fileprivate func signOutWhereverLeft() {
        if state == .runningForeground, buttons["Sign in"].exists {
            return
        }
        terminate()
        launch()
        if firstScreen() == .signedIn {
            signOutFromAnyScreen()
        }
    }

    /// Signs out from whatever screen the app is on, when it is signed in: a sheet on top is closed
    /// first, then through Settings from a shell's avatar, or the standing screen's own sign-out.
    @MainActor
    fileprivate func signOutFromAnyScreen() {
        guard state == .runningForeground, !buttons["Sign in"].exists else {
            return
        }
        closeSheet(timeout: UITestTimeout.step)
        let avatar = buttons["Profile and settings"].firstMatch
        if avatar.exists {
            XCTAssertTrue(avatar.waitUntilHittable(), "The avatar cannot be tapped: \(debugDescription)")
            signOut(timeout: UITestTimeout.step)
            return
        }
        let signOut = buttons["Sign Out"].firstMatch
        XCTAssertTrue(signOut.waitUntilHittable(), "The screen offers no sign-out: \(debugDescription)")
        signOut.tap()
        XCTAssertTrue(
            buttons["Sign in"].waitForExistence(timeout: UITestTimeout.step),
            "Signing out did not reach sign-in: \(debugDescription)")
    }
}
