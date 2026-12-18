// ABOUTME: End-to-end tests of the session: hosted sign-in to home and sign-out, and a hosted page closed unused.
// ABOUTME: Also a session the server ended ("Sign in again"), a pending account checked again, and a suspended one.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class SessionUITests: XCTestCase {
    /// Signing in through the hosted page redeems one code and lands on home; signing out says
    /// so and asks the server to revoke the session's refresh token.
    @MainActor
    func testSignInReachesHomeAndSignsOut() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()
        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.launch),
            "Signing in never reached home: \(app.debugDescription)")
        auditScreen("Home", in: app)
        XCTAssertEqual(codeCount(athlete), 1, "The code was not redeemed exactly once.")
        XCTAssertFalse(app.buttons["Sign in"].exists, "Home still offers to sign in.")

        app.signOut(timeout: UITestTimeout.step)
        auditScreen("Sign-in, signed out notice", in: app)
        XCTAssertTrue(app.element("You are signed out of Dravr.").exists, "Signing out does not say it happened.")
        let logout = athlete.bodies(of: "POST", "/api/auth/logout")
        XCTAssertEqual(logout.count, 1, "The server was not asked to end the session.")
        XCTAssertTrue(
            logout.first.map { $0.contains(ScriptedAthlete.refreshToken) } ?? false,
            "The logout did not name the refresh token to revoke.")
    }

    /// Closing the hosted page is not a failure: the app is back on sign-in, says nothing went
    /// wrong, and redeems no code.
    @MainActor
    func testClosingTheHostedPageLeavesSignInWithoutAnError() throws {
        let athlete = try serveAthlete()
        athlete.showHostedPage(true)
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()

        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(
            cancel.waitForExistence(timeout: UITestTimeout.launch),
            "The hosted page never opened: \(app.debugDescription)")
        cancel.tap()
        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(
            signIn.waitForExistence(timeout: UITestTimeout.step), "Closing the page did not return to sign-in.")
        XCTAssertTrue(signIn.waitUntilHittable(), "Sign-in stayed covered after the page closed.")
        waitFor(signIn, NSPredicate(format: "enabled == true"), in: app, "Sign-in stayed busy after the page closed.")
        XCTAssertFalse(
            app.element("Sign-in didn't go through. Try again.").exists,
            "A closed page is reported as a failed sign-in.")
        XCTAssertTrue(
            app.element("Sign in to pick up your thread and your plan.").exists, "The sign-in sentence is missing.")
        XCTAssertEqual(athlete.count("POST /oauth/token"), 0, "A code was redeemed although the page was closed.")
    }

    /// A session the server no longer honours ends on the next check: the app asks to sign in
    /// again and says why, and signing in again opens home.
    @MainActor
    func testAnEndedSessionAsksToSignInAgain() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Signing in never reached home.")

        athlete.endSession()
        app.leaveAndReturn()
        let again = app.buttons["Sign in again"]
        XCTAssertTrue(
            again.waitForExistence(timeout: UITestTimeout.step),
            "An ended session did not ask to sign in again: \(app.debugDescription)")
        auditScreen("Sign-in, session expired", in: app)
        XCTAssertTrue(app.element("Your session expired. Sign in again.").exists, "The expiry is not explained.")
        XCTAssertTrue(
            athlete.bodies(of: "POST", "/oauth/token").contains {
                $0.contains("grant_type=refresh_token")
            }, "The app gave up without trying its refresh token.")

        let redeemed = codeCount(athlete)
        app.signInThroughHostedPage(button: "Sign in again")
        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.launch), "Signing in again never reached home.")
        XCTAssertEqual(codeCount(athlete), redeemed + 1, "Signing in again redeemed no new code.")
    }

    /// A pending account waits on its own screen, which offers a way to write to support; "Check
    /// again" asks the server, which still says pending, and once the account is approved the same
    /// button opens home.
    @MainActor
    func testPendingAccountChecksAgainAndOpensOnceActive() throws {
        let athlete = try serveAthlete(standing: .pending)
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()

        XCTAssertTrue(
            app.element("Account pending approval").waitForExistence(timeout: UITestTimeout.launch),
            "A pending account did not land on the waiting screen: \(app.debugDescription)")
        auditScreen("Account pending", in: app)
        XCTAssertTrue(app.element(containing: "Your account isn't active yet.").exists, "The waiting screen says why.")
        XCTAssertFalse(app.composer.exists, "A pending account reached the thread.")
        assertSupportMailFallsBackToTheAddress(from: app.buttons["Need help? Email support"], in: app)

        // On the hosted runner a tap sent as soon as the waiting screen existed, just after the
        // hosted page closed, never reached the button: wait until it can be tapped.
        let checkAgain = app.buttons["Check again"]
        XCTAssertTrue(checkAgain.waitUntilHittable(), "Check again stayed covered after the hosted page closed.")
        let refreshes = refreshCount(athlete)
        checkAgain.tap()
        XCTAssertTrue(
            app.element(containing: "Still waiting.").waitForExistence(timeout: UITestTimeout.step),
            "A check that found the account still pending does not say so.")
        auditScreen("Account pending, still waiting", in: app)
        XCTAssertGreaterThan(refreshCount(athlete), refreshes, "Check again never asked the server.")

        athlete.setStanding(.active)
        XCTAssertTrue(checkAgain.waitUntilHittable(), "Check again stayed covered after the first check.")
        checkAgain.tap()
        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.step),
            "An approved account did not open home: \(app.debugDescription)")
    }

    /// An account suspended mid-session is shown the suspended screen on the next check, which
    /// names Dravr support and its address, writes to it, and signs out.
    @MainActor
    func testSuspendedAccountShowsTheSuspendedScreenAndSignsOut() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Signing in never reached home.")

        athlete.setStanding(.suspended)
        app.leaveAndReturn()
        XCTAssertTrue(
            app.element("Account suspended").waitForExistence(timeout: UITestTimeout.step),
            "A suspended account kept its home: \(app.debugDescription)")
        auditScreen("Account suspended", in: app)
        XCTAssertTrue(
            app.element(containing: "write to Dravr support at \(Self.supportAddress)").exists,
            "The suspension does not say who to contact: \(app.debugDescription)")
        XCTAssertFalse(app.composer.exists, "The thread stayed reachable behind the suspension.")
        assertSupportMailFallsBackToTheAddress(
            from: app.buttons["Email support"], in: app, audit: "Account suspended, no mail app")

        app.buttons["Sign out"].tap()
        XCTAssertTrue(
            app.buttons["Sign in"].waitForExistence(timeout: UITestTimeout.step), "Signing out did not reach sign-in.")
        XCTAssertEqual(athlete.count("POST /api/auth/logout"), 1, "The server was not asked to end the session.")
    }

    /// A suspension met by a refresh keeps the sign-in: the suspended screen shows over the kept
    /// session, and once the suspension is lifted the same refresh token resumes it with no new
    /// sign-in.
    @MainActor
    func testSuspensionMetByARefreshResumesOnceLifted() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Signing in never reached home.")
        let signIns = codeCount(athlete)

        athlete.setStanding(.suspended)
        athlete.tokenLifetime.lapseAccessToken()
        let refreshes = refreshCount(athlete)
        app.leaveAndReturn()
        XCTAssertTrue(
            app.element("Account suspended").waitForExistence(timeout: UITestTimeout.step),
            "A refresh refused for suspension did not show the suspended screen: \(app.debugDescription)")
        XCTAssertGreaterThan(refreshCount(athlete), refreshes, "The lapsed token was never renewed.")
        XCTAssertTrue(app.buttons["Sign out"].exists, "The suspended screen does not keep the session.")

        athlete.setStanding(.active)
        app.leaveAndReturn()
        XCTAssertTrue(
            app.composer.waitForExistence(timeout: UITestTimeout.step),
            "A lifted suspension did not resume the session: \(app.debugDescription)")
        XCTAssertEqual(codeCount(athlete), signIns, "Resuming asked for a new sign-in.")
    }

    /// An account denied the refresh grant itself is signed out, and the sign-in screen says why.
    @MainActor
    func testDeniedGrantSignsOutAndSaysWhy() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Signing in never reached home.")

        athlete.tokenLifetime.denyGrant()
        athlete.tokenLifetime.lapseAccessToken()
        app.leaveAndReturn()
        XCTAssertTrue(
            app.buttons["Sign in"].waitForExistence(timeout: UITestTimeout.step),
            "A denied grant kept the session: \(app.debugDescription)")
        auditScreen("Sign-in, permission denied", in: app)
        XCTAssertTrue(
            app.element(containing: "You don't have permission to do that.").exists,
            "The sign-in screen does not say why the session ended.")
    }

    /// A refresh refused with a reason this build does not know, or with none, keeps the session:
    /// no sign-in screen, no standing screen, and the next refresh the server accepts resumes it
    /// with no new sign-in.
    @MainActor
    func testUnknownRefusalKeepsTheSession() throws {
        let athlete = try serveAthlete()
        let app = launchApp(.signedOut)
        app.signInThroughHostedPage()
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Signing in never reached home.")
        let signIns = codeCount(athlete)

        for reason in ["account_frozen", nil] as [String?] {
            let refreshes = refreshCount(athlete)
            athlete.tokenLifetime.refuseRefresh(reason: reason)
            athlete.tokenLifetime.lapseAccessToken()
            app.leaveAndReturn()
            waitUntil("The lapsed token was never renewed (reason \(reason ?? "none")).") {
                self.refreshCount(athlete) > refreshes
            }
            // The refresh reached the server; give the app the time to act on its refusal.
            XCTAssertFalse(
                app.buttons["Sign in"].waitForExistence(timeout: Self.refusalSettle),
                "A refusal with reason \(reason ?? "none") signed out.")
            XCTAssertTrue(
                app.composer.exists, "A refusal with reason \(reason ?? "none") left home: \(app.debugDescription)")
            XCTAssertFalse(app.element("Account suspended").exists, "An unknown refusal read as a suspension.")
            XCTAssertFalse(app.element("Account pending approval").exists, "An unknown refusal read as pending.")
            XCTAssertEqual(athlete.count("POST /api/auth/logout"), 0, "The kept session was revoked.")
        }

        athlete.tokenLifetime.allowRefresh()
        let refreshes = refreshCount(athlete)
        app.leaveAndReturn()
        waitUntil("The session never renewed once the server accepted it.") {
            self.refreshCount(athlete) > refreshes
        }
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.step), "The session did not resume.")
        XCTAssertEqual(codeCount(athlete), signIns, "Resuming asked for a new sign-in.")
    }

    /// How long a refused refresh is given to change the screen before the test reads it unchanged.
    private static let refusalSettle: TimeInterval = 3

    /// The token requests that refreshed the session, by their grant.
    private func refreshCount(_ athlete: ScriptedAthlete) -> Int {
        athlete.bodies(of: "POST", "/oauth/token").filter {
            $0.contains("grant_type=refresh_token")
        }.count
    }

    /// The token requests that redeemed a sign-in code.
    private func codeCount(_ athlete: ScriptedAthlete) -> Int {
        athlete.bodies(of: "POST", "/oauth/token").filter {
            $0.contains("grant_type=authorization_code")
        }.count
    }
}
