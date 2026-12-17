// ABOUTME: End-to-end tests of the root's one sheet, athlete and coach: the legal notice, a linked check-in, Settings.
// ABOUTME: Whichever arrives second waits for the first to close and then opens; nothing is dropped, the gate's case included.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class RootSheetsUITests: XCTestCase {
    /// The heading of the notice period's prompt, which the accept screen shares.
    private static let noticeHeading = "Before you continue"
    /// How long a sheet that must not open is given to open anyway.
    private static let settle: TimeInterval = 3

    override func setUp() {
        continueAfterFailure = false
    }

    /// The check-in a notification's link asks for while the notice is up waits behind the notice,
    /// and opens once the athlete closes it.
    @MainActor
    func testTheCheckInAskedForUnderTheNoticeOpensOnceTheNoticeCloses() throws {
        _ = try serveAthlete(standing: .legalNotice)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(
            app.element(Self.noticeHeading).waitForExistence(timeout: UITestTimeout.launch),
            "An account in its notice period was not offered the notice: \(app.debugDescription)")
        auditScreen("Legal notice", in: app)

        try openCheckInLink()
        XCTAssertFalse(
            app.navigationBars["Check-in"].waitForExistence(timeout: Self.settle),
            "The check-in opened over the notice: \(app.debugDescription)")
        XCTAssertTrue(app.element(Self.noticeHeading).exists, "The check-in link took the notice away.")
        closeNotice(app)

        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The check-in asked for under the notice never opened: \(app.debugDescription)")
        auditScreen("Check-in sheet as a root sheet", in: app)
        XCTAssertFalse(app.element(Self.noticeHeading).exists, "The notice came back over the check-in.")
        closeCheckIn(app)
    }

    /// A connect link opened while the notice is up waits behind it, and opens the data sources on
    /// the provider's consents once the athlete closes it.
    @MainActor
    func testAConnectLinkOpenedUnderTheNoticeOpensOnceTheNoticeCloses() throws {
        _ = try serveAthlete(standing: .legalNotice)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(
            app.element(Self.noticeHeading).waitForExistence(timeout: UITestTimeout.launch),
            "An account in its notice period was not offered the notice: \(app.debugDescription)")

        try open("dravr://connect/garmin")
        XCTAssertFalse(
            app.navigationBars["Data sources"].waitForExistence(timeout: Self.settle),
            "The data sources opened over the notice: \(app.debugDescription)")
        XCTAssertTrue(app.element(Self.noticeHeading).exists, "The connect link took the notice away.")
        closeNotice(app)

        for screen in ["Before you connect Garmin", "Data sources"] {
            let close = app.navigationBars[screen].buttons["Close"]
            XCTAssertTrue(
                close.waitUntilHittable(),
                "The link opened under the notice never reached \(screen): \(app.debugDescription)")
            close.tap()
            XCTAssertTrue(
                app.navigationBars[screen].waitForNonExistence(timeout: UITestTimeout.step), "\(screen) stayed open.")
        }
    }

    /// A notice that falls due while the check-in is open waits for the check-in to close; the
    /// athlete's answer in progress is not taken away.
    @MainActor
    func testANoticeDueUnderAnOpenCheckInOpensOnceTheCheckInCloses() throws {
        let athlete = try serveAthlete()
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(app.composer.waitForExistence(timeout: UITestTimeout.launch), "Home never opened.")

        try openCheckInLink()
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The check-in sheet never opened: \(app.debugDescription)")
        athlete.setStanding(.legalNotice)
        // The session is read again on the way back, which brings the notice due.
        app.leaveAndReturn()
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The notice took the open check-in away: \(app.debugDescription)")
        XCTAssertFalse(
            app.element(Self.noticeHeading).waitForExistence(timeout: Self.settle),
            "The notice opened over the check-in: \(app.debugDescription)")
        closeCheckIn(app)

        XCTAssertTrue(
            app.element(Self.noticeHeading).waitForExistence(timeout: UITestTimeout.step),
            "The notice due under the check-in never opened: \(app.debugDescription)")
        closeNotice(app)
    }

    /// A notice that falls due again while the athlete has Settings open waits for Settings to
    /// close, then opens.
    @MainActor
    func testANoticeDueUnderOpenSettingsOpensOnceSettingsClose() throws {
        _ = try serveAthlete(standing: .legalNotice)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(app.element(Self.noticeHeading).waitForExistence(timeout: UITestTimeout.launch))
        closeNotice(app)

        app.openSettingsFromHome()
        // The session is read again on the way back, which brings the closed notice due again.
        app.leaveAndReturn()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step),
            "The notice took the open Settings away: \(app.debugDescription)")
        XCTAssertFalse(
            app.element(Self.noticeHeading).waitForExistence(timeout: Self.settle),
            "The notice opened over Settings: \(app.debugDescription)")
        app.navigationBars["Settings"].buttons["Close"].tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForNonExistence(timeout: UITestTimeout.step), "Settings stayed.")

        XCTAssertTrue(
            app.element(Self.noticeHeading).waitForExistence(timeout: UITestTimeout.step),
            "The notice due under Settings never opened: \(app.debugDescription)")
        closeNotice(app)
    }

    /// The notice swiped away, like its close, opens the check-in that waited under it.
    @MainActor
    func testTheCheckInWaitingUnderTheNoticeOpensWhenTheNoticeIsSwipedAway() throws {
        _ = try serveAthlete(standing: .legalNotice)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        let heading = app.element(Self.noticeHeading)
        XCTAssertTrue(heading.waitForExistence(timeout: UITestTimeout.launch))

        try openCheckInLink()
        XCTAssertFalse(
            app.navigationBars["Check-in"].waitForExistence(timeout: Self.settle),
            "The check-in opened over the notice: \(app.debugDescription)")
        // A drag from the sheet's top edge to the foot of the screen, which a short swipe over
        // the notice's scrolling page does not reach.
        let top = heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(
            CGVector(dx: 0, dy: -24))
        top.press(
            forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 700)), withVelocity: .fast,
            thenHoldForDuration: 0)
        XCTAssertTrue(heading.waitForNonExistence(timeout: UITestTimeout.step), "The notice stayed after a swipe.")

        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The check-in that waited under the notice never opened: \(app.debugDescription)")
        closeCheckIn(app)
    }

    /// The check-in a link asks for on the blocking gate waits for the acceptance, then opens.
    @MainActor
    func testTheCheckInAskedForOnTheGateOpensOnceTheTermsAreAccepted() throws {
        _ = try serveAthlete(standing: .legalOutstanding)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        let accept = app.buttons["Agree and continue"]
        XCTAssertTrue(accept.waitUntilHittable(timeout: UITestTimeout.launch), "The gate never opened.")

        try openCheckInLink()
        XCTAssertFalse(
            app.navigationBars["Check-in"].waitForExistence(timeout: Self.settle),
            "The check-in opened over the gate: \(app.debugDescription)")
        app.switches["legal.agree"].tap()
        accept.tap()

        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The check-in asked for on the gate never opened: \(app.debugDescription)")
        closeCheckIn(app)
    }

    /// A coach in a notice period is offered the notice over their pages once the roster is read,
    /// and Settings opens once it is closed: the coach's shell presents through the same root.
    @MainActor
    func testACoachIsOfferedTheNoticeOverTheirPagesAndSettingsOpenAfterIt() throws {
        _ = try serveCoach(noticeOwed: true)
        let app = XCUIApplication.english()
        app.launch()
        app.signInThroughHostedPage()
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(
            app.element(Self.noticeHeading).waitForExistence(timeout: UITestTimeout.launch),
            "A coach in their notice period was not offered the notice: \(app.debugDescription)")
        XCTAssertTrue(
            app.coachPage("Athletes").waitForExistence(timeout: UITestTimeout.step),
            "The notice is not over the coach's pages: \(app.debugDescription)")
        auditScreen("Legal notice over coach pages", in: app)
        closeNotice(app)

        let profile = app.buttons["Profile and settings"].firstMatch
        XCTAssertTrue(profile.waitUntilHittable(), "Aujourd'hui offers no profile: \(app.debugDescription)")
        auditScreen("Coach, pages after the notice", in: app)
        profile.tap()
        let settings = app.navigationBars["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITestTimeout.step), "Settings never opened.")
        auditScreen("Settings, coach", in: app)
        settings.buttons["Close"].tap()
        XCTAssertTrue(settings.waitForNonExistence(timeout: UITestTimeout.step), "Settings stayed.")
    }

    /// Opens the check-in the way a notification's own tap does: through the app's link.
    @MainActor
    private func openCheckInLink() throws {
        try open("dravr://check-in")
    }

    /// Closes the notice with its own button, which leaves the acceptance owed.
    @MainActor
    private func closeNotice(_ app: XCUIApplication) {
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitUntilHittable(), "The notice offers no close: \(app.debugDescription)")
        close.tap()
        XCTAssertTrue(
            app.element(Self.noticeHeading).waitForNonExistence(timeout: UITestTimeout.step),
            "The notice stayed after it was closed.")
    }

    /// Closes the check-in with its bar's close button.
    @MainActor
    private func closeCheckIn(_ app: XCUIApplication) {
        let close = app.navigationBars["Check-in"].buttons["Close"]
        XCTAssertTrue(close.waitUntilHittable(), "The check-in offers no close: \(app.debugDescription)")
        close.tap()
        XCTAssertTrue(app.navigationBars["Check-in"].waitForNonExistence(timeout: UITestTimeout.step))
    }
}
