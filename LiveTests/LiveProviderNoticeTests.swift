// ABOUTME: Connecting TrainingPeaks or COROS on a real server states their exposure notice first and holds Continue until it is ticked.
// ABOUTME: Stops before the provider's own page, so no credential reaches it (the React Native app's settings/10 and settings/11).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `mobiletest@pierre.dev`, whose TrainingPeaks and COROS cards the seeders arm to ask for the
/// notice (`consent_required`), and who has accepted neither.
final class LiveProviderNoticeTests: XCTestCase {
    /// The providers whose connect owes a notice, as the cards name them.
    private static let noticeProviders = ["TrainingPeaks", "COROS"]
    /// Screens scrolled at most to reach a card.
    private static let maxScrolls = 6

    override func setUp() {
        continueAfterFailure = false
    }

    /// For each provider the server flags, Connect opens the notice before anything else: its
    /// title, the box to tick, and Continue held until the box is ticked. Closing it connects
    /// nothing.
    func testConnectStatesTheNoticeAndHoldsContinueUntilItIsTicked() async throws {
        let account = try LiveAccount.of(.notice)
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let server = try await LiveSession.signIn(account, at: try XCTUnwrap(URL(string: address.baseURL)))
        let cards = try await Self.cards(of: server)
        for name in Self.noticeProviders {
            let card = try XCTUnwrap(cards[name], "The server offers \(account.email) no \(name) card.")
            XCTAssertEqual(card["consent_required"] as? Bool, true, "The server does not ask for \(name)'s notice.")
            XCTAssertEqual(card["connected"] as? Bool, false, "\(name) is already connected, so no connect can start.")
        }

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.buttons["Profile and settings"].tap()
            let sources = app.element(containing: "Data sources")
            XCTAssertTrue(sources.waitForExistence(timeout: LiveTiming.step), "Settings has no Data sources row.")
            sources.tap()
            for name in Self.noticeProviders {
                Self.assertNotice(of: name, in: app)
            }
            app.navigationBars["Data sources"].buttons.firstMatch.tap()
            app.endLiveTest()
        }
        let after = try await Self.cards(of: server)
        for name in Self.noticeProviders {
            XCTAssertEqual(after[name]?["connected"] as? Bool, false, "Closing the notice connected \(name).")
        }
    }

    /// Connects `name` from Data sources and checks its notice comes first and holds Continue
    /// until it is accepted, then closes it.
    @MainActor
    private static func assertNotice(of name: String, in app: XCUIApplication) {
        let connect = app.buttons["Connect \(name)"]
        for _ in 0..<maxScrolls where !(connect.exists && connect.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(connect.waitForExistence(timeout: LiveTiming.step), "\(name) offers no connect.")
        connect.tap()
        let sheet = app.navigationBars["Before you connect \(name)"]
        XCTAssertTrue(
            sheet.waitForExistence(timeout: LiveTiming.step),
            "Connect \(name) did not state the notice first; the app shows: \(app.debugDescription)")
        let proceed = app.buttons["Continue"]
        XCTAssertTrue(proceed.exists, "The notice offers no Continue.")
        XCTAssertFalse(proceed.isEnabled, "Continue is enabled before the notice is accepted.")
        // The sheet's own box, by its sentence: the screen under the sheet has switches too.
        let accept = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "I understand that \(name)"))
            .firstMatch
        XCTAssertTrue(accept.exists, "The notice has no box to tick.")
        // The switch sits at the row's trailing edge; the row's label does not toggle it.
        accept.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: proceed)
        XCTAssertEqual(
            XCTWaiter.wait(for: [enabled], timeout: LiveTiming.step), .completed,
            "Continue stays held once the notice is accepted.")
        sheet.buttons.firstMatch.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: LiveTiming.step), "The notice did not close.")
    }

    /// The server's provider cards, by display name.
    private static func cards(of server: LiveSession) async throws -> [String: [String: Any]] {
        let read = try await server.get("/api/providers")
        let providers = (read.json as? [String: Any])?["providers"] as? [[String: Any]] ?? []
        return Dictionary(
            providers.compactMap { card in (card["display_name"] as? String).map { ($0, card) } },
            uniquingKeysWith: { first, _ in first })
    }
}
