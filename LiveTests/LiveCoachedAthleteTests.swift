// ABOUTME: A coached athlete's Settings on a real server: the coach row from /api/groups/mine, the data sources from /api/providers.
// ABOUTME: And nothing the server does not back: the React Native app's "hallucinated elements" guards, held on the native list.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `coach-home-00@pierre.dev`: a member of a group a human coach runs, with a Strava source.
final class LiveCoachedAthleteTests: XCTestCase {
    /// Screens scrolled at most to reach a row of a long list.
    private static let maxScrolls = 6

    override func setUp() {
        continueAfterFailure = false
    }

    private func liveSession() async throws -> LiveSession {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        return try await LiveSession.signIn(
            try LiveAccount.of(.coached), at: try XCTUnwrap(URL(string: address.baseURL)))
    }

    /// Settings names the human coach of each group the athlete is coached in, as the server's
    /// member groups say, and the row opens what that coach can and cannot see.
    func testSettingsNamesTheCoachTheServerHasAndOpensTheirScreen() async throws {
        let account = try LiveAccount.of(.coached)
        let server = try await liveSession()
        let mine = try await server.get("/api/groups/mine")
        let groups = (mine.json as? [String: Any])?["groups"] as? [[String: Any]] ?? []
        let coached = try XCTUnwrap(
            groups.first { $0["role"] as? String == "member" && $0["coach_display_name"] is String },
            "The server holds no coached group for \(account.email), so the coach row cannot be proved.")
        let coach = try XCTUnwrap(coached["coach_display_name"] as? String)
        let group = try XCTUnwrap(coached["name"] as? String)

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.buttons["Profile and settings"].tap()
            let row = app.buttons["\(coach) · your coach, \(group)"]
            XCTAssertTrue(
                row.waitForExistence(timeout: LiveTiming.step),
                "Settings does not name \(coach) as the coach of \(group); it shows: \(app.debugDescription)")
            row.tap()
            XCTAssertTrue(
                app.navigationBars[group].waitForExistence(timeout: LiveTiming.step), "The coach row opened no screen.")
            XCTAssertTrue(
                app.staticTexts["What your human coach can do"].waitForExistence(timeout: LiveTiming.step),
                "The coach screen does not say what the coach can do.")
            XCTAssertTrue(
                app.element(containing: "\(coach) sees your training, your plan and your messages here.").exists,
                "The coach screen does not say what \(coach) sees.")
            app.navigationBars[group].buttons.firstMatch.tap()
            app.endLiveTest()
        }
    }

    /// Settings shows the rows the server backs and none of the ones the React Native app once
    /// drew without a server behind them (settings/05 and settings/06): no health export, no email
    /// updates, no made-up totals.
    func testSettingsShowsOnlyWhatTheServerBacks() async throws {
        let account = try LiveAccount.of(.coached)
        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.buttons["Profile and settings"].tap()
            XCTAssertTrue(
                app.navigationBars["Settings"].waitForExistence(timeout: LiveTiming.step), "Settings did not open.")
            XCTAssertTrue(
                app.element(labelled: "Signed in as \(account.email)").waitForExistence(timeout: LiveTiming.step),
                "Settings does not say who is signed in.")
            for row in ["Data sources", "Notifications", "Check-ins", "Language", "Delete account", "Sign Out"] {
                XCTAssertTrue(app.element(containing: row).exists, "Settings has no \(row) row.")
            }
            for unbacked in ["Apple Health", "Export Data", "Push Notifications", "Email Updates", "127", "89", "12"] {
                XCTAssertFalse(
                    app.element(labelled: unbacked).exists,
                    "Settings shows \"\(unbacked)\", which no server read backs.")
            }
            app.endLiveTest()
        }
    }

    /// Data sources lists every provider the server offers the athlete, each with its description,
    /// the connected one with a way to disconnect and the others with a way to connect.
    func testDataSourcesListEveryProviderTheServerOffers() async throws {
        let account = try LiveAccount.of(.coached)
        let server = try await liveSession()
        let read = try await server.get("/api/providers")
        let providers = (read.json as? [String: Any])?["providers"] as? [[String: Any]] ?? []
        XCTAssertFalse(providers.isEmpty, "The server offers no provider, so the screen cannot be compared.")
        let rows: [ProviderRow] = providers.compactMap {
            guard let name = $0["display_name"] as? String, let description = $0["description"] as? String else {
                return nil
            }
            return ProviderRow(name: name, description: description, connected: $0["connected"] as? Bool ?? false)
        }
        XCTAssertEqual(rows.count, providers.count, "A provider of the server's list has no name or description.")
        XCTAssertTrue(rows.contains { $0.connected }, "\(account.email) has no connected source to read.")

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.buttons["Profile and settings"].tap()
            let sources = app.element(containing: "Data sources")
            XCTAssertTrue(sources.waitForExistence(timeout: LiveTiming.step), "Settings has no Data sources row.")
            sources.tap()
            XCTAssertTrue(
                app.navigationBars["Data sources"].waitForExistence(timeout: LiveTiming.step),
                "Data sources did not open.")
            for row in rows {
                let card = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label BEGINSWITH %@", "\(row.name), \(row.description)")).firstMatch
                let action = app.buttons[row.connected ? "Disconnect \(row.name)" : "Connect \(row.name)"]
                for _ in 0..<Self.maxScrolls where !(card.exists && card.isHittable) {
                    app.swipeUp()
                }
                XCTAssertTrue(
                    card.waitForExistence(timeout: LiveTiming.step), "\(row.name) is not listed with its description.")
                XCTAssertTrue(
                    action.exists, "\(row.name) offers no \(row.connected ? "disconnect" : "connect") action.")
                XCTAssertEqual(
                    card.label.hasSuffix(", Connected"), row.connected,
                    "\(row.name) reads \(row.connected ? "not " : "")connected against the server: \(card.label)")
            }
            app.navigationBars["Data sources"].buttons.firstMatch.tap()
            app.endLiveTest()
        }
    }
}

/// One provider card as the server lists it: what its row on Data sources must read.
private struct ProviderRow {
    let name: String
    let description: String
    let connected: Bool
}
