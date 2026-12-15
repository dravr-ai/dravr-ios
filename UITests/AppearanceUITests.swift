// ABOUTME: End-to-end check of the main screens in dark mode at the largest accessibility text size, on a dark simulator.
// ABOUTME: Asserts layout facts: key labels drawn in full, inside the screen, hittable, 44 pt targets, and a dark surface.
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
    /// switcher and Settings each draw their key labels in full, inside the screen, on a dark
    /// surface, with every key control reachable and large enough.
    @MainActor
    func testMainScreensHoldInDarkAtTheLargestTextSize() throws {
        let athlete = try serveAthlete(home: .rooms)
        let app = XCUIApplication.english()
        app.launchArguments += Self.largestText
        app.launch()
        defer { app.signOut(timeout: UITestTimeout.step) }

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
        assertReadable(app.staticTexts["No plan yet"].firstMatch, in: app)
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
        strip.tap()
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: UITestTimeout.step), "The Today sheet never opened.")
        assertDark(app, "the Today sheet")
        assertControl(week, in: app)
        assertControl(app.buttons["Today"].firstMatch, in: app)
        auditScreen("Today sheet, dark, largest text", in: app)
        app.buttons["Done"].firstMatch.tap()

        app.buttons["Profile and settings"].tap()
        let sources = app.staticTexts["Data sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: UITestTimeout.step), "Settings never opened.")
        assertDark(app, "Settings")
        for label in ["Data sources", "Notifications", "Check-ins", "Delete account", "Sign Out"] {
            assertReadable(app.element(label), in: app)
        }
        auditScreen("Settings, dark, largest text", in: app)
        app.buttons["Close"].firstMatch.tap()
    }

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
