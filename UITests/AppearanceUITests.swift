// ABOUTME: End-to-end check of the main screens in dark mode at the largest accessibility text size, on a dark simulator.
// ABOUTME: Asserts layout facts: key labels drawn in full, inside the screen, hittable, 44 pt targets, a dark surface, a small foot.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Vision
import XCTest

/// Runs on a simulator whose appearance is dark: the gate's dark run sets it with `simctl`, since
/// `XCUIDevice.appearance` leaves this runtime's appearance unchanged.
final class AppearanceUITests: XCTestCase {
    /// The largest accessibility text size.
    private static let largestText = [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    /// In dark mode at the largest text size, sign-in, the threads list with its strip (its last
    /// row scrolled clear of the strip and the search button), the failure bar, the Today sheet's
    /// switcher and its check-in row, and Settings each draw their key labels in full, inside the
    /// screen, on a dark surface, with every key control reachable and large enough.
    @MainActor
    func testMainScreensHoldInDarkAtTheLargestTextSize() throws {
        let athlete = try serveAthlete(home: .rooms)
        let app = launchApp(.signedOut, arguments: Self.largestText)

        let sentence = app.staticTexts["Sign in to pick up your thread and your plan."].firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: UITestTimeout.launch), "Sign-in never appeared.")
        // Each screen's audit runs after its layout checks: the Dynamic Type audit changes the text
        // size and back, and after that round trip XCTest read the offline bar's Retry as out of
        // reach though a tap still worked, so a check made after it would test the audit's wake.
        assertDark(app, "sign-in")
        assertReadable(sentence, in: app)
        assertControl(app.buttons["Sign in"], in: app)
        auditScreen("Sign-in, dark, largest text", in: app)
        app.buttons["Sign in"].tap()

        let room = app.staticTexts[ScriptedAthlete.openedRoom].firstMatch
        XCTAssertTrue(room.waitForExistence(timeout: UITestTimeout.launch), "The threads list never appeared.")
        assertDark(app, "the threads list")
        assertReadable(room, in: app)
        let strip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
        assertControl(strip, in: app)
        assertDraws("No plan yet", in: strip)
        auditScreen("Threads list, dark, largest text", in: app)

        athlete.setHome(.offline)
        app.leaveAndReturn()
        let offline = app.staticTexts["You're offline. Check your connection and try again."].firstMatch
        XCTAssertTrue(offline.waitForExistence(timeout: UITestTimeout.step), "The failure bar never appeared.")
        assertReadable(offline, in: app)
        assertControl(app.buttons["Retry"].firstMatch, in: app)
        auditScreen("Threads list offline, dark, largest text", in: app)
        athlete.setHome(.rooms)
        app.buttons["Retry"].firstMatch.tap()
        XCTAssertTrue(
            offline.waitForNonExistence(timeout: UITestTimeout.step),
            "The failure bar stayed after the server answered.")

        assertLastRowScrollsClear(of: strip, in: app)
        assertTodaySheet(openedFrom: strip, in: app)

        app.buttons["Profile and settings"].tap()
        let sources = app.staticTexts["Data sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: UITestTimeout.step), "Settings never opened.")
        assertDark(app, "Settings")
        for label in ["Data sources", "Notifications", "Check-ins", "Delete account", "Sign out"] {
            assertReadable(app.element(label), in: app)
        }
        auditScreen("Settings, dark, largest text", in: app)
        app.buttons["Close"].firstMatch.tap()
    }

    /// In dark mode at the largest text size, the Week view of an athlete with no plan draws its
    /// heading in full on a dark surface, over its one empty state, with its paging controls
    /// reachable and large enough.
    @MainActor
    func testTheWeekViewHoldsInDarkAtTheLargestTextSize() throws {
        _ = try serveAthlete()
        let app = launchApp(.athlete, arguments: Self.largestText)

        let strip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: UITestTimeout.launch), "The Today strip never appeared.")
        strip.tap()
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: UITestTimeout.step), "The Today sheet never opened.")
        week.tap()
        let previous = app.buttons["Previous week"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: UITestTimeout.step), "The Week view never opened.")
        assertDark(app, "the Week view")
        assertReadable(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This week'")).firstMatch, in: app)
        assertControl(previous, in: app)
        auditScreen("Today sheet, Week pane, dark, largest text", in: app)
        app.closeSheet(timeout: UITestTimeout.step)
    }

    /// In dark mode at the largest text size the foot of the athlete's own thread leaves it the
    /// screen: the Today strip keeps to one line with its title drawn whole, and the composer to
    /// one line until the person writes. Then the strip steps aside and the composer grows until
    /// its placeholder, whom the message goes to, is drawn whole.
    @MainActor
    func testTheThreadsFootStaysSmallAtTheLargestTextSize() throws {
        _ = try serveAthlete()
        let app = launchApp(.athlete, arguments: Self.largestText)

        let strip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
        let composer = app.composer
        let send = app.buttons["Send"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: UITestTimeout.launch), "The thread never opened.")
        XCTAssertTrue(strip.waitUntilHittable(), "The thread has no Today strip.")
        assertDark(app, "the thread")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(
            strip.frame.height, window.height * Self.stripShare, "The strip \(strip.frame) takes more than a line.")
        XCTAssertGreaterThanOrEqual(strip.frame.height, 44, "The strip is under 44 pt.")
        assertDraws("No plan yet", in: strip)
        XCTAssertLessThanOrEqual(
            window.maxY - strip.frame.minY, window.height * Self.footShare,
            "The strip \(strip.frame) and the composer \(composer.frame) take too much of the thread's screen.")
        let idle = send.frame.maxY - composer.frame.minY
        auditScreen("Thread, dark, largest text", in: app)

        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: UITestTimeout.step), "No keyboard came up.")
        XCTAssertTrue(strip.waitForNonExistence(timeout: UITestTimeout.step), "The strip stayed while writing.")
        let writing = send.frame.maxY - composer.frame.minY
        XCTAssertGreaterThan(writing, idle, "The composer did not grow to show whom the message goes to.")
        let field = CGRect(x: window.minX, y: composer.frame.minY, width: window.width, height: writing)
        let drawn = Self.words(
            Self.recognizedText(in: XCUIScreen.main.screenshot().image, of: window, cropping: field))
        XCTAssertTrue(drawn.contains("dravr"), "The placeholder is not drawn whole; drawn: \(drawn)")
        auditScreen("Thread, writing, dark, largest text", in: app)
        app.scrollViews.firstMatch.swipeDown()
    }

    /// In dark mode at the largest text size, the header of the athlete's own thread is one button,
    /// large enough and inside the screen, even when the agent that leads it has a long name.
    @MainActor
    func testTheOwnThreadsHeaderHoldsInDarkAtTheLargestTextSize() throws {
        let lead = "Norwegian Double Threshold Agent"
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let pierre = ScriptedPierre(
            rows: ScriptedPierre.history(pairs: 1), turns: [], lead: lead, issuer: address.baseURL)
        let server = try ScriptedServer.start(port: address.port, timeout: UITestTimeout.step, router: pierre.answer)
        addTeardownBlock { server.stop() }
        let app = launchApp(.athlete, arguments: Self.largestText)

        let header = app.navigationBars.buttons["\(ScriptedPierre.productName), \(lead)"]
        XCTAssertTrue(header.waitForExistence(timeout: UITestTimeout.launch), "The header does not name the lead.")
        assertDark(app, "the thread")
        assertControl(header, in: app)
        assertDraws(ScriptedPierre.productName, in: header)
        assertDraws(lead, in: header)
        auditScreen("Thread, long lead name, dark, largest text", in: app)
    }

    /// The most of the screen the one-line strip takes at the largest text size.
    private static let stripShare = 0.1
    /// The most of the screen the strip and the idle composer under it take at the largest text
    /// size, down to the screen's edge: before, they took over 40 %.
    private static let footShare = 0.3

    /// Opens the Today sheet from `strip` and checks it: its switcher, and the day's check-in, still
    /// to answer, which is the timeline's one control; then closes it.
    @MainActor
    private func assertTodaySheet(openedFrom strip: XCUIElement, in app: XCUIApplication) {
        strip.tap()
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: UITestTimeout.step), "The Today sheet never opened.")
        assertDark(app, "the Today sheet")
        assertControl(week, in: app)
        assertControl(app.buttons["Today"].firstMatch, in: app)
        let checkIn = app.buttons["Answer today's check-in"].firstMatch
        assertControl(checkIn, in: app)
        assertReadable(checkIn, in: app)
        auditScreen("Today sheet, dark, largest text", in: app)
        app.buttons["Close"].firstMatch.tap()
    }

    /// In dark mode at the largest text size, the coach's screen draws its summary, a notice's
    /// short statement and a held consent's row in full, keeps a notice's answer and a switch large
    /// enough to tap, and the consent sheet an answer opens is dark, shows its whole text, and keeps
    /// both of its answers reachable.
    @MainActor
    func testCoachScreenHoldsInDarkAtTheLargestTextSize() throws {
        _ = try serveAthlete()
        let app = launchApp(.athlete, arguments: Self.largestText)
        app.openSettingsFromHome()
        let coach = ScriptedAthlete.coachName
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(coach) · your coach")).firstMatch
        app.scroll(app.topList, to: row)
        row.tap()

        // Every layout check runs before the screen's audit: the audit's Dynamic Type round trip
        // leaves XCTest reading the screen wrong (see the main screens' test above).
        let sees = app.element(containing: "\(coach) sees: your training")
        XCTAssertTrue(sees.waitForExistence(timeout: UITestTimeout.step), "The coach's screen never opened.")
        assertDark(app, "the coach's screen")
        assertReadable(sees, in: app)
        assertReadable(app.element("Not shared: your wellness data and your health records."), in: app)
        // The first notice, right under the summary, and its answer that keeps sharing.
        let statement = app.element(containing: "\(coach)'s AI tools, such as Claude, can read")
        slowlyScroll(to: statement, in: app)
        assertReadable(statement, in: app)
        let keepSharing = app.buttons["Keep sharing"].firstMatch
        slowlyScroll(to: keepSharing, in: app)
        assertControl(keepSharing, in: app)
        let sharing = app.switches.matching(NSPredicate(format: "label == 'Share my training with my coach'"))
            .firstMatch
        slowlyScroll(to: sharing, in: app)
        assertControl(sharing, in: app)
        // A switch's words are drawn above it at this size, hidden from VoiceOver, which reads
        // them on the switch: a held consent's row, one element, is read for its words instead.
        let wellness = app.element("Wellness data")
        slowlyScroll(to: wellness, in: app)
        assertReadable(wellness, in: app)

        slowlyScroll(to: keepSharing, in: app, .towardsStart)
        app.scroll(app.topList, to: keepSharing, whenAbsent: .towardsStart)
        keepSharing.tap()
        let text = app.element(containing: "may process it outside Québec")
        XCTAssertTrue(text.waitForExistence(timeout: UITestTimeout.step), "Keep sharing did not ask first.")
        assertDark(app, "the consent sheet")
        let cancel = app.buttons["Cancel"].firstMatch
        // The sheet's body is the scroll view drawn last; its answers end it at this size.
        let sheet = app.scrollViews.element(boundBy: max(app.scrollViews.count - 1, 0))
        for answer in [app.buttons["coach-consent-allow"], cancel] {
            app.scroll(sheet, to: answer)
            XCTAssertTrue(answer.waitUntilHittable(), "\"\(answer.label)\" cannot be tapped on the consent sheet.")
            XCTAssertGreaterThanOrEqual(answer.frame.height, 44, "\"\(answer.label)\" is under 44 pt.")
        }
        auditScreen("Coach consent sheet, dark, largest text", in: app)
        cancel.tap()
        XCTAssertTrue(text.waitForNonExistence(timeout: UITestTimeout.step), "Cancel did not close the consent sheet.")
        auditScreen("Coach relationship, dark, largest text", in: app)
        app.navigationBars[coach].buttons.firstMatch.tap()
        app.closeSheet(timeout: UITestTimeout.step)
    }

    /// Swipes the list slowly towards `element` until it is drawn. At the largest text size the
    /// coach's screen runs to many screens of tall rows, and a full swipe's momentum carries a
    /// row the size of the screen past the moment it is drawn.
    @MainActor
    private func slowlyScroll(
        to element: XCUIElement, in app: XCUIApplication, _ direction: ScrollDirection = .towardsEnd
    ) {
        for _ in 0..<Self.slowSwipes where !element.exists {
            switch direction {
            case .towardsEnd: app.topList.swipeUp(velocity: .slow)
            case .towardsStart: app.topList.swipeDown(velocity: .slow)
            }
        }
    }

    /// Slow swipes enough to cross the coach's screen at the largest text size.
    private static let slowSwipes = 30

    // MARK: - Layout facts

    /// The label reads in full on screen: it lies inside the screen's width, and its last word is
    /// drawn in its frame, which a truncated line replaces with an ellipsis. A word the largest
    /// sizes hyphenate across two lines (iOS 27.2 draws "Notifica-" over "tions" on an iPhone 17)
    /// is drawn in full, so two drawn words that join into it count; a truncated "Notific…" never
    /// does.
    @MainActor
    private func assertReadable(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        app.scroll(app.topList, to: element)
        XCTAssertTrue(element.exists, "\"\(element.label)\" is not on screen.", line: line)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(
            element.frame.minX, window.minX, "\"\(element.label)\" starts off screen.", line: line)
        XCTAssertLessThanOrEqual(
            element.frame.maxX, window.maxX + 0.5, "\"\(element.label)\" runs off screen.", line: line)
        let drawn = Self.words(Self.recognizedText(in: element))
        let expected = Self.words(element.label)
        let joined = zip(drawn, drawn.dropFirst()).map { $0 + $1 }
        XCTAssertTrue(
            expected.last.map { drawn.contains($0) || joined.contains($0) } ?? false,
            "\"\(element.label)\" is cut short on screen; drawn: \(drawn.joined(separator: " "))", line: line)
    }

    /// `text` is drawn whole in `element`, whose label may say more: Vision reads its last word in
    /// the element's own pixels, where a line cut short ends on an ellipsis instead.
    @MainActor
    private func assertDraws(_ text: String, in element: XCUIElement, line: UInt = #line) {
        let drawn = Self.words(Self.recognizedText(in: element))
        XCTAssertTrue(
            Self.words(text).last.map(drawn.contains) ?? false,
            "\"\(text)\" is not drawn whole in \"\(element.label)\"; drawn: \(drawn.joined(separator: " "))",
            line: line)
    }

    /// The control can be tapped where it is drawn, inside the screen, at least 44 pt tall.
    @MainActor
    private func assertControl(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        app.scroll(app.topList, to: element)
        XCTAssertTrue(element.waitUntilHittable(), "\"\(element.label)\" cannot be tapped.", line: line)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(
            window.insetBy(dx: -0.5, dy: -0.5).contains(element.frame), "\"\(element.label)\" leaves the screen.",
            line: line)
        XCTAssertGreaterThanOrEqual(element.frame.height, 44, "\"\(element.label)\" is under 44 pt.", line: line)
    }

    /// The list scrolls its last row wholly clear of what floats over its foot: the Today strip and
    /// the search button under it. A row may pass under them while the list scrolls; the last one
    /// must not stay there, or its words could never be read whole nor its row tapped clear. The
    /// screen is audited there.
    @MainActor
    private func assertLastRowScrollsClear(of strip: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        let list = app.topList
        let search = app.buttons["Search"].firstMatch
        for _ in 0..<Self.swipesToTheEnd {
            list.swipeUp()
        }
        // The last row by its name, since a lazy list numbers only the rows it holds.
        let last = list.cells.containing(NSPredicate(format: "label CONTAINS %@", ScriptedAthlete.otherRoom)).firstMatch
        XCTAssertTrue(last.waitUntilHittable(), "The list's last row cannot be tapped.", line: line)
        var foot = strip.frame.minY
        if search.exists {
            foot = min(foot, search.frame.minY)
        } else {
            XCTFail("The list offers no search button: \(app.debugDescription)", line: line)
        }
        XCTAssertLessThanOrEqual(
            last.frame.maxY, foot + 0.5,
            "The list's last row \(last.frame) cannot be scrolled clear of the strip \(strip.frame) and the "
                + "search button \(search.frame).", line: line)
        auditScreen("Threads list scrolled to its end, dark, largest text", in: app)
    }

    /// Swipes enough to reach the end of the scripted list at the largest text size, three rows of
    /// about a screen each.
    private static let swipesToTheEnd = 4

    /// The screen is drawn dark: the surface at its middle, left edge is a dark colour.
    @MainActor
    private func assertDark(_ app: XCUIApplication, _ screen: String, line: UInt = #line) {
        let luminance = Self.luminance(of: XCUIScreen.main.screenshot().image, across: 0.02, down: 0.5)
        XCTAssertLessThan(
            luminance, 0.3,
            "\(screen) is not drawn dark (luminance \(luminance)). The suite runs on a simulator set to dark "
                + "(`xcrun simctl ui <id> appearance dark`), as the gate's dark run sets it.", line: line)
    }

    // MARK: - Reading the pixels

    /// The text Vision reads in the element's own screenshot.
    @MainActor
    private static func recognizedText(in element: XCUIElement) -> String {
        guard let image = element.screenshot().image.cgImage else {
            return ""
        }
        return recognizedText(in: image)
    }

    /// The text Vision reads in the part of a screenshot of `screen` that `rect`, in points, covers.
    private static func recognizedText(in screenshot: UIImage, of screen: CGRect, cropping rect: CGRect) -> String {
        guard let whole = screenshot.cgImage, screen.width > 0 else {
            return ""
        }
        let scale = CGFloat(whole.width) / screen.width
        let pixels = CGRect(
            x: (rect.minX - screen.minX) * scale, y: (rect.minY - screen.minY) * scale, width: rect.width * scale,
            height: rect.height * scale)
        guard let image = whole.cropping(to: pixels) else {
            return ""
        }
        return recognizedText(in: image)
    }

    /// The text Vision reads in `image`.
    private static func recognizedText(in image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// The words of `text`, lowercased, apostrophes and punctuation dropped.
    private static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
    }

    /// The relative luminance of the pixel at the normalized point (`across`, `down`) of `image`.
    private static func luminance(of image: UIImage, across: CGFloat, down: CGFloat) -> Double {
        guard let cgImage = image.cgImage,
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return 1
        }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        context.draw(cgImage, in: CGRect(x: -across * width, y: -(1 - down) * height, width: width, height: height))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else {
            return 1
        }
        return (0.2126 * Double(data[0]) + 0.7152 * Double(data[1]) + 0.0722 * Double(data[2])) / 255
    }
}
