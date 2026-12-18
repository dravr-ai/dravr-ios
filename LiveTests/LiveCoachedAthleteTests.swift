// ABOUTME: A coached athlete's Settings on a real server: the coach row from /api/groups/mine, the data sources from /api/providers.
// ABOUTME: Nothing the server does not back, and an answer about the coach the server stores and then owes no notice for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `coach-home-00@pierre.dev`: a member of a group a human coach runs, with a Strava source.
final class LiveCoachedAthleteTests: XCTestCase {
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
                app.navigationBars[coach].waitForExistence(timeout: LiveTiming.step), "The coach row opened no screen.")
            // The summary leads the screen; the notices the member has not answered yet come next,
            // so the rows below them may be drawn only once scrolled to.
            let sees = app.element(containing: "\(coach) sees: your training")
            app.scroll(app.topList, to: sees)
            XCTAssertTrue(sees.exists, "The coach screen does not say what \(coach) sees.")
            XCTAssertTrue(
                app.element(containing: "Your coach in \(group)").exists, "The summary does not name \(group).")
            let permissions = app.staticTexts["What your human coach can do"]
            app.scroll(app.topList, to: permissions)
            XCTAssertTrue(permissions.exists, "The coach screen does not say what the coach can do.")
            app.navigationBars[coach].buttons.firstMatch.tap()
            app.endLiveTest()
        }
    }

    /// The missed-session check answered on the coach's screen is the app's real write
    /// (`PUT …/coach-consents` with `missed_session_check` alone), and the server stores it: the
    /// check stays on, the answer is stamped, and the notice is no longer due. The answer re-grants
    /// what the seeded member already has, so a run changes nothing but the stamp. A member who
    /// answered in an earlier run of the same stack has no notice left; the switch then sends the
    /// same write twice, off and on, ending where it began. Whatever the run's outcome, the check is
    /// put back on through the API afterwards, so a run that fails between the two flips does not
    /// leave the stack's member with the check off for the next run.
    func testTheMissedSessionAnswerIsStoredAndEndsItsNotice() async throws {
        let account = try LiveAccount.of(.coached)
        let server = try await liveSession()
        let mine = try await server.get("/api/groups/mine")
        let groups = (mine.json as? [String: Any])?["groups"] as? [[String: Any]] ?? []
        let coached = try XCTUnwrap(
            groups.first { $0["role"] as? String == "member" && $0["coach_display_name"] is String },
            "The server holds no coached group for \(account.email), so no answer can be given.")
        let coach = try XCTUnwrap(coached["coach_display_name"] as? String)
        let group = try XCTUnwrap(coached["name"] as? String)
        let consentsPath = "/api/groups/\(try XCTUnwrap(coached["id"] as? String))/members/me/coach-consents"
        addTeardownBlock {
            let restored = try await server.put(consentsPath, json: ["missed_session_check": true])
            XCTAssertEqual(restored.status, 200, "The missed-session check could not be put back on after the run.")
        }
        let read = try await server.get(consentsPath)
        let before = try XCTUnwrap(read.json as? [String: Any])
        XCTAssertEqual(
            before["missed_session_check_supported"] as? Bool, true, "The seeded relationship offers no check.")
        XCTAssertEqual(before["missed_session_check"] as? Bool, true, "The seeded member's check is not on.")
        let due = try XCTUnwrap(before["missed_session_notice_due"] as? Bool, "The consents carry no notice flag.")

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            app.buttons["Profile and settings"].tap()
            let row = app.buttons["\(coach) · your coach, \(group)"]
            XCTAssertTrue(row.waitForExistence(timeout: LiveTiming.step), "Settings does not list \(coach).")
            row.tap()
            XCTAssertTrue(
                app.navigationBars[coach].waitForExistence(timeout: LiveTiming.step), "The coach row opened no screen.")
            if due {
                app.answerMissedSessionNotice()
            } else {
                let check = "Missed planned sessions"
                app.flipCheck(check, to: "0")
                app.flipCheck(check, to: "1")
            }
            // Confirmed under the notices left, or under the switch: scrolled to either way.
            let confirmed = app.element(containing: "Sharing updated")
            _ = confirmed.waitForExistence(timeout: LiveTiming.step)
            app.scroll(app.topList, to: confirmed)
            XCTAssertTrue(confirmed.exists, "The stored answer is not confirmed: \(app.debugDescription)")
            app.navigationBars[coach].buttons.firstMatch.tap()
            app.endLiveTest()
        }

        let reread = try await server.get(consentsPath)
        let after = try XCTUnwrap(reread.json as? [String: Any])
        XCTAssertEqual(after["missed_session_check"] as? Bool, true, "The check is not on after the answer.")
        XCTAssertEqual(after["missed_session_notice_due"] as? Bool, false, "The server still owes the notice.")
        XCTAssertTrue(after["missed_session_check_at"] is String, "The server did not stamp the answer.")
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
            // A Form builds only the rows on screen, so each row is scrolled to before it is read,
            // and the rows no server backs are looked for on each screen those stops show.
            let unbackedRows = [
                "Apple Health", "Export Data", "Push Notifications", "Email Updates", "127", "89", "12",
            ]
            let rows = [
                "Data sources", "Notifications", "Check-ins", "Language", "Help center", "Email support",
                "Delete account", "Sign out",
            ]
            for row in rows {
                let element = app.element(containing: row)
                app.scroll(app.topList, to: element)
                XCTAssertTrue(element.exists, "Settings has no \(row) row.")
                for unbacked in unbackedRows {
                    XCTAssertFalse(
                        app.element(labelled: unbacked).exists,
                        "Settings shows \"\(unbacked)\", which no server read backs.")
                }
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
                app.scroll(app.topList, to: card)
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

/// The coach screen's steps the missed-session test takes, on the app under test.
extension XCUIApplication {
    /// The consent sheet's answer that grants (`CoachConsentSheet.allowIdentifier`).
    static let consentAllow = "coach-consent-allow"

    /// Taps the notice's Keep on, allows it on the consent sheet that shows the notice's whole
    /// text, and waits for the notice to go.
    @MainActor
    func answerMissedSessionNotice() {
        let notice = element(labelled: "Missed planned sessions")
        XCTAssertTrue(
            notice.waitForExistence(timeout: LiveTiming.step),
            "The server owes the notice and the screen does not show it: \(debugDescription)")
        let keepOn = buttons["Keep on"]
        scroll(topList, to: keepOn)
        keepOn.tap()
        allowOnConsentSheet()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: notice)
        XCTAssertEqual(
            XCTWaiter.wait(for: [gone], timeout: LiveTiming.step), .completed,
            "Keep on did not close the notice: \(debugDescription)")
    }

    /// Flips the switch whose label starts with `label` and waits until it shows `value` and takes
    /// a tap again. Turning it on asks first, on the consent sheet, which is allowed. The switch
    /// shows the value asked for as soon as it is written, and stays disabled until the server
    /// stored it and the relationship was read again; only then is the value the server's, and the
    /// next flip lands on an enabled switch.
    @MainActor
    func flipCheck(_ label: String, to value: String) {
        let check = switches.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        scroll(topList, to: check)
        XCTAssertTrue(check.isEnabled, "\(label) cannot be flipped: \(debugDescription)")
        // The switch is drawn at the row's trailing edge; a tap on the row's middle lands on its words.
        check.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        if value == "1" {
            allowOnConsentSheet()
        }
        let held = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@ AND enabled == true", value), object: check)
        XCTAssertEqual(
            XCTWaiter.wait(for: [held], timeout: LiveTiming.step), .completed,
            "\(label) did not hold \(value) with its write ended: \(debugDescription)")
    }

    /// Allows the answer the consent sheet asks about, once the sheet shows it.
    @MainActor
    func allowOnConsentSheet() {
        let allow = buttons[Self.consentAllow]
        XCTAssertTrue(
            allow.waitForExistence(timeout: LiveTiming.step),
            "The answer did not ask first on the consent sheet: \(debugDescription)")
        allow.tap()
    }
}
