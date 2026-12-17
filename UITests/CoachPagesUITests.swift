// ABOUTME: End-to-end tests of the coach's two pages: the swipe and the labels, what Moi holds, the brief's links, the page reopened.
// ABOUTME: Served by the scripted coach, whose own thread holds a morning brief beside their athletes' rooms.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class CoachPagesUITests: XCTestCase {
    private static let ownMessagesRoute = "GET /api/chat/conversations/\(ScriptedCoach.ownThreadID)/messages"
    private static let openTopicRoute = "POST /api/chat/personal/topics"
    private static let ownComposer = "Message to Dravr"
    /// How long something that must not appear is waited for before it counts as absent.
    private static let settle: TimeInterval = 2

    /// A coach who trains swipes from their day to their own thread and back, then goes by the labels.
    /// « Athletes » says something waits there; « Me » says nothing. The brief counts as read only
    /// once the coach is on its page, and the bar stays through it all.
    @MainActor
    func testACoachWhoTrainsSwipesToTheirOwnSideAndBack() throws {
        let coach = try serveCoach()
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }
        let athletes = app.coachPage("Athletes")
        let own = app.coachPage("Me")
        XCTAssertTrue(athletes.isSelected, "The first page is not Athletes: \(app.debugDescription)")
        waitFor(
            athletes, NSPredicate(format: "value == 'Something is waiting for you'"), in: app,
            "Athletes does not say something waits.")
        XCTAssertEqual(own.value as? String ?? "", "", "Me carries a mark.")
        auditScreen("Coach, Athletes", in: app)
        waitUntil("The coach's own thread was not read ahead.") { coach.count(Self.ownMessagesRoute) > 0 }
        XCTAssertFalse(coach.readTheirOwnThread, "The brief was marked read from the other page.")

        app.swipeLeft()
        waitFor(own, NSPredicate(format: "isSelected == true"), in: app, "The swipe did not reach Me.")
        let brief = app.element(containing: ScriptedCoach.briefText)
        XCTAssertTrue(brief.waitUntilHittable(), "Me does not show the brief: \(app.debugDescription)")
        XCTAssertTrue(app.element(containing: ScriptedCoach.ownQuestion).exists, "The coach's own words are missing.")
        XCTAssertTrue(app.buttons["This week's plan"].waitUntilHittable(), "Me has no plan button.")
        XCTAssertTrue(todayStrip(in: app).waitUntilHittable(), "Me has no Today strip: \(app.debugDescription)")
        waitUntil("The brief on screen was never marked read.") { coach.readTheirOwnThread }
        XCTAssertEqual(coach.refusedMarks, 0, "The read marker named a row of another thread.")
        auditScreen("Coach, Me", in: app)

        app.swipeRight()
        waitFor(athletes, NSPredicate(format: "isSelected == true"), in: app, "The swipe back did not reach Athletes.")
        XCTAssertTrue(app.staticTexts["Today"].waitUntilHittable(), "The coach's day is not back on screen.")
        own.tap()
        waitFor(own, NSPredicate(format: "isSelected == true"), in: app, "The label did not open Me.")
        XCTAssertTrue(brief.waitUntilHittable(), "The label opened no thread.")
        athletes.tap()
        waitFor(athletes, NSPredicate(format: "isSelected == true"), in: app, "The label did not open Athletes.")
        XCTAssertFalse(app.buttons["This week's plan"].exists, "Athletes keeps the plan button of Me.")
    }

    /// The strip on Me opens the coach's own Today, as it does an athlete's.
    @MainActor
    func testTheStripOpensTheCoachsOwnToday() throws {
        _ = try serveCoach()
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        let strip = todayStrip(in: app)
        XCTAssertTrue(strip.waitUntilHittable(), "Me has no Today strip: \(app.debugDescription)")
        auditScreen("Coach, opened on Me", in: app)
        strip.tap()
        // Only the sheet has the week, and the steps of the session the strip names.
        XCTAssertTrue(
            app.buttons["Week"].firstMatch.waitForExistence(timeout: UITestTimeout.step),
            "The strip did not open Today: \(app.debugDescription)")
        XCTAssertTrue(
            app.element(containing: "Warm-up").waitForExistence(timeout: UITestTimeout.step),
            "Today does not hold the coach's session.")
        app.closeSheet(timeout: UITestTimeout.step)
    }

    /// A coach who does not train still has both pages: Me is their thread alone, with its brief and
    /// its composer, no strip and no plan.
    @MainActor
    func testACoachWhoDoesNotTrainHasTheirThreadAlone() throws {
        _ = try serveCoach(training: ScriptedCoach.invited)
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.briefText).waitUntilHittable(timeout: UITestTimeout.launch),
            "Me does not show the brief: \(app.debugDescription)")
        XCTAssertTrue(
            app.buttons["This week's plan"].waitForNonExistence(timeout: UITestTimeout.step),
            "A coach who does not train has a plan button.")
        XCTAssertTrue(
            todayStrip(in: app).waitForNonExistence(timeout: UITestTimeout.step),
            "A coach who does not train has a Today strip.")
        XCTAssertTrue(
            app.element(Self.ownComposer).waitForExistence(timeout: UITestTimeout.step),
            "Me has no composer: \(app.debugDescription)")
        auditScreen("Coach, Me, does not train", in: app)
    }

    /// A coach's answer in Settings decides what Me holds, with no relaunch: turning « I train too » on
    /// brings the strip and the plan button, and turning it off takes them away.
    @MainActor
    func testTheTrainingSettingDecidesWhatTheirSideHolds() throws {
        _ = try serveCoach(training: ScriptedCoach.Training(trains: false, completedHealthCheck: true))
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(
            todayStrip(in: app).waitForNonExistence(timeout: UITestTimeout.launch), "The strip shows before they train."
        )
        answerInSettings("1", in: app)
        XCTAssertTrue(todayStrip(in: app).waitUntilHittable(), "The strip did not come: \(app.debugDescription)")
        XCTAssertTrue(app.buttons["This week's plan"].waitUntilHittable(), "The plan button did not come.")

        answerInSettings("0", in: app)
        XCTAssertTrue(
            todayStrip(in: app).waitForNonExistence(timeout: UITestTimeout.step), "The strip stayed once they said no.")
        XCTAssertFalse(app.buttons["This week's plan"].exists, "The plan button stayed once they said no.")
        XCTAssertTrue(app.element(containing: ScriptedCoach.briefText).waitUntilHittable(), "Their thread went too.")
    }

    /// A name under « Open in To handle » opens that athlete's room in the app, which the server is
    /// told of, and the way back leads to Me.
    @MainActor
    func testTheBriefsLinkOpensTheAthletesRoom() throws {
        let coach = try serveCoach()
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        let link = app.links["Inès"].firstMatch
        XCTAssertTrue(link.waitUntilHittable(), "The brief has no link to Inès: \(app.debugDescription)")
        link.tap()
        XCTAssertTrue(
            app.element(containing: "Only you can see this · Inès can't").waitForExistence(timeout: UITestTimeout.step),
            "The link did not open Inès's room: \(app.debugDescription)")
        waitUntil("Opening Inès from the brief was not told to the server.") {
            coach.bodies(of: "POST", "/api/coach/brief/opened").contains { $0.contains(ScriptedCoach.inesID) }
        }
        app.navigationBars.buttons["BackButton"].tap()
        waitFor(
            app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The way back left Me.")
    }

    /// The brief's link to someone who stopped sharing since opens their page in the browser, where the
    /// web says where they stand: the app has no room of theirs to open.
    @MainActor
    func testTheBriefsLinkToSomeoneNotSharingOpensTheWeb() throws {
        let coach = try serveCoach()
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        let link = app.links["Maude"].firstMatch
        XCTAssertTrue(link.waitUntilHittable(), "The brief has no link to Maude: \(app.debugDescription)")
        link.tap()
        let browser = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(browser.wait(for: .runningForeground, timeout: UITestTimeout.launch), "No browser opened.")
        app.activate()
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The coach is not on Me.")
        XCTAssertEqual(coach.count("POST /api/coach/brief/opened"), 0, "The server was told a room opened.")
    }

    /// A coach with no thread of their own gets one when they go to Me, and not before.
    @MainActor
    func testAThreadIsOpenedOnlyOnceTheCoachIsOnTheirSide() throws {
        let coach = try serveCoach(ownThread: .none)
        let app = launchCoach()
        defer { app.signOut(timeout: UITestTimeout.step) }
        waitUntil("The app never asked for the coach's own thread.") { coach.count("GET /api/chat/personal") > 0 }
        XCTAssertFalse(
            app.element(containing: ScriptedCoach.welcomeText).waitForExistence(timeout: Self.settle),
            "A thread showed before the coach went to it.")
        XCTAssertEqual(coach.count(Self.openTopicRoute), 0, "A thread was opened for a coach who never went to Me.")
        app.coachPage("Me").tap()
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.welcomeText).waitUntilHittable(), "No thread opened on Me.")
        XCTAssertEqual(coach.count(Self.openTopicRoute), 1, "The thread was not opened once.")
    }

    /// The app reopens on the page this device showed last; the check-in's link opens on Me, where the
    /// coach's check-in is.
    @MainActor
    func testTheAppReopensOnTheLastPageAndACheckInOpensOnTheirSide() throws {
        _ = try serveCoach()
        let app = launchCoach(on: nil)
        defer { app.signOut(timeout: UITestTimeout.step) }
        app.coachPage("Athletes").tap()
        waitFor(app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app, "Athletes did not open.")
        app.coachPage("Me").tap()
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "Me did not open.")
        app.terminate()
        app.launch()
        signInAgain(app)
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The app reopened elsewhere.")
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.briefText).waitUntilHittable(), "The app reopened on another page.")

        app.coachPage("Athletes").tap()
        waitFor(app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app, "Athletes did not open.")
        try open("dravr://check-in")
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.step),
            "The check-in did not open: \(app.debugDescription)")
        app.closeSheet(timeout: UITestTimeout.step)
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The check-in is not on Me.")
    }

    /// A check-in link that launches the app opens it over Me, whatever page was shown last: the page
    /// is chosen before the pages are first laid out.
    @MainActor
    func testACheckInLinkThatLaunchesTheAppOpensItOnTheirSide() throws {
        _ = try serveCoach()
        let app = launchCoach(on: nil)
        defer { app.signOut(timeout: UITestTimeout.step) }
        app.coachPage("Athletes").tap()
        waitFor(app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app, "Athletes did not open.")
        app.terminate()
        try open("dravr://check-in")
        signInAgain(app)
        XCTAssertTrue(
            app.navigationBars["Check-in"].waitForExistence(timeout: UITestTimeout.launch),
            "The link did not open the check-in: \(app.debugDescription)")
        app.closeSheet(timeout: UITestTimeout.step)
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The bar is not on Me.")
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.briefText).waitUntilHittable(),
            "The bar says Me over another page: \(app.debugDescription)")
    }

    /// A check-in link is no check-in for a coach who does not train: it opens their side alone.
    @MainActor
    func testACheckInLinkAsksNothingOfACoachWhoDoesNotTrain() throws {
        _ = try serveCoach(training: ScriptedCoach.invited)
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        XCTAssertTrue(
            todayStrip(in: app).waitForNonExistence(timeout: UITestTimeout.launch), "The strip shows for no training.")
        app.coachPage("Athletes").tap()
        waitFor(app.coachPage("Athletes"), NSPredicate(format: "isSelected == true"), in: app, "Athletes did not open.")
        try open("dravr://check-in")
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The link did not open Me.")
        XCTAssertFalse(
            app.navigationBars["Check-in"].waitForExistence(timeout: Self.settle), "The check-in opened all the same.")
    }

    /// A reply that creates a group opens the group's thread over Me, where the coach waited for it.
    @MainActor
    func testACreatedGroupOpensOverTheirSide() throws {
        let coach = try serveCoach()
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        askForAGroup(in: app, of: coach)
        coach.groupReply.open()
        let back = app.navigationBars.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: UITestTimeout.step), "The group did not open.")
        XCTAssertTrue(
            app.element(containing: ScriptedCoach.createdGroupName).waitForExistence(timeout: UITestTimeout.step),
            "Another thread opened: \(app.debugDescription)")
        back.tap()
    }

    /// A coach who opened an athlete's room while that reply was being written stays in it.
    @MainActor
    func testAReplyOnTheirSideLeavesTheRoomTheCoachOpened() throws {
        let coach = try serveCoach()
        let app = launchCoach(on: .own)
        defer { app.signOut(timeout: UITestTimeout.step) }
        askForAGroup(in: app, of: coach)
        app.links["Inès"].firstMatch.tap()
        let room = app.element(containing: "Only you can see this · Inès can't")
        XCTAssertTrue(room.waitForExistence(timeout: UITestTimeout.step), "Inès's room did not open.")
        let reads = coach.count("GET /api/chat/conversations")
        coach.groupReply.open()
        waitUntil("The reply that moved the thread was not followed.") {
            coach.count("GET /api/chat/conversations") > reads
        }
        XCTAssertFalse(
            room.waitForNonExistence(timeout: Self.settle), "The reply took the coach out of Inès's room.")
        app.navigationBars.buttons["BackButton"].tap()
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The way back left Me.")
    }

    /// On its side, the phone still stops on one page, its control on that page.
    @MainActor
    func testThePagesHoldInLandscape() throws {
        _ = try serveCoach()
        let app = launchCoach()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer {
            XCUIDevice.shared.orientation = .portrait
            app.signOut(timeout: UITestTimeout.step)
        }
        XCTAssertTrue(app.staticTexts["Today"].waitUntilHittable(), "Turned, the coach's day left the screen.")
        auditScreen("Coach, Athletes, landscape", in: app)
        app.swipeLeft()
        waitFor(app.coachPage("Me"), NSPredicate(format: "isSelected == true"), in: app, "The swipe did not reach Me.")
        let composer = app.element(Self.ownComposer)
        XCTAssertTrue(composer.waitUntilHittable(), "Me has no composer: \(app.debugDescription)")
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(composer.frame), "The composer \(composer.frame) runs past the screen \(screen).")
        // The thread's own scroll view, inside the one that holds the pages: a page narrower than the
        // screen leaves the edge of the page beside it showing.
        let pages = app.scrollViews.containing(NSPredicate(format: "label CONTAINS %@", ScriptedCoach.ownQuestion))
        let thread = pages.element(boundBy: max(pages.count - 1, 0)).frame
        XCTAssertLessThanOrEqual(thread.minX, screen.minX, "Athletes shows beside Me: \(thread) in \(screen).")
        XCTAssertGreaterThanOrEqual(thread.maxX, screen.maxX, "Me stops short of the screen: \(thread) in \(screen).")
        auditScreen("Coach, Me, landscape", in: app)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(composer.waitUntilHittable(), "Turned back, the page is not Me.")
        XCTAssertTrue(app.coachPage("Me").isSelected, "Turned back, the control left Me.")
        // The other way round: « Me » is the second page, so a wider page moves it the most. A tap where the
        // composer is drawn says more than `isHittable`, which a simulator just turned answers no to at
        // times while the tap lands.
        XCUIDevice.shared.orientation = .landscapeLeft
        waitFor(
            composer, NSPredicate { _, _ in app.windows.firstMatch.frame.width > app.windows.firstMatch.frame.height },
            in: app, "The app did not turn.")
        composer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: UITestTimeout.step),
            "Turned on Me, a tap on its composer does nothing: \(app.debugDescription)")
        XCTAssertTrue(app.coachPage("Me").isSelected, "Turned on Me, the control left Me.")
    }

    /// Asks the agent for a group on Me, and waits until the server is writing the reply it holds.
    @MainActor
    private func askForAGroup(in app: XCUIApplication, of coach: ScriptedCoach) {
        let composer = app.element(Self.ownComposer)
        XCTAssertTrue(composer.waitUntilHittable(timeout: UITestTimeout.launch), "Me has no composer.")
        composer.tap()
        composer.typeText(ScriptedCoach.createGroup)
        app.buttons["Send"].tap()
        waitUntil("The words never reached the coach's own thread.") {
            coach.count("POST /api/chat/conversations/\(ScriptedCoach.ownThreadID)/messages") == 1
        }
        // The keyboard covers the brief's links.
        app.swipeDown()
    }

    /// Opens Settings, flips « I train too » until it reads `value`, and closes Settings.
    @MainActor
    private func answerInSettings(_ value: String, in app: XCUIApplication) {
        app.buttons["Profile and settings"].firstMatch.tap()
        let setting = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'I train too'")).firstMatch
        XCTAssertTrue(setting.waitForExistence(timeout: UITestTimeout.step), "Settings has no setting.")
        let control = setting.switches.firstMatch
        (control.exists ? control : setting).tap()
        waitFor(setting, NSPredicate(format: "value == %@", value), in: app, "The setting did not turn to \(value).")
        app.closeSheet(timeout: UITestTimeout.step)
    }

    /// Signs in when a relaunch lands on sign-in: the gate's unsigned app has no Keychain to keep the
    /// session in.
    @MainActor
    private func signInAgain(_ app: XCUIApplication) {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: UITestTimeout.launch), "The app did not open.")
        if app.buttons["Sign in"].waitForExistence(timeout: UITestTimeout.step) {
            app.signInThroughHostedPage()
        }
    }

    @MainActor
    private func todayStrip(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Threshold run' OR label BEGINSWITH 'Today'"))
            .firstMatch
    }
}

extension XCUIApplication {
    /// The label of one of the coach's pages, in the control at the bar's centre. The way back from a
    /// room pushed over a page carries that page's name too, and is not it.
    func coachPage(_ title: String) -> XCUIElement {
        navigationBars.buttons.matching(
            NSPredicate(format: "label == %@ AND identifier != 'BackButton'", title)
        ).firstMatch
    }
}
