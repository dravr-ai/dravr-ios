// ABOUTME: An athlete with no thread signs in on a real server: the thread home opens survives a relaunch, Today reads their week.
// ABOUTME: The server's today in the athlete's own time zone is the day the strip and the week raise, whatever the device says.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// `planathlete@pierre.dev`, seeded with a live season, a coached squad and no thread.
final class LiveAthleteTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func liveSession() async throws -> LiveSession {
        let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
        let base = try XCTUnwrap(URL(string: address.baseURL))
        return try await LiveSession.signIn(try LiveAccount.of(.athlete), at: base)
    }

    /// An athlete the server holds no thread for signs in through the hosted page and lands in the
    /// one thread the app opens for them, which the server then lists: their room in the group they
    /// are a member of (the seed puts this athlete in a coached squad, and home opens a member's
    /// missing room), or, for an athlete in no group, the personal thread a topic opens. A relaunch
    /// reopens it without asking them to sign in again. The live half of the React Native app's
    /// login/06, home/01 and seeded-session suites.
    func testSignInOpensThePersonalThreadAndARelaunchKeepsTheSession() async throws {
        let account = try LiveAccount.of(.athlete)
        let server = try await liveSession()
        let before = try await server.get("/api/chat/conversations")
        XCTAssertEqual(
            (before.json as? [String: Any])?["total"] as? Int, 0,
            "The athlete already has a thread, so this run cannot prove the app opens one: run on a fresh stack.")
        let mine = try await server.get("/api/groups/mine")
        let groupID = ((mine.json as? [String: Any])?["groups"] as? [[String: Any]])?.first?["id"] as? String

        await MainActor.run {
            let app = XCUIApplication.live()
            app.launchSignedOut()
            app.signIn(as: account)
            XCTAssertTrue(
                app.composer.waitForExistence(timeout: LiveTiming.launch),
                "Home did not open on one thread; the shell shows: \(app.debugDescription)")
            XCTAssertFalse(app.buttons["Sign in"].exists, "The sign-in screen is still up.")
            // Thread-first: no tab bar, so no retired tab can come back (chat/09 of the React Native app).
            XCTAssertEqual(app.tabBars.count, 0, "The signed-in shell has a tab bar.")
            if groupID == nil {
                let agentLine = app.agentRows(matching: ".+").firstMatch
                XCTAssertTrue(
                    agentLine.waitForExistence(timeout: LiveTiming.step),
                    "The opened personal thread shows none of the agent's words.")
            }

            app.terminate()
            app.launch()
            XCTAssertTrue(
                app.composer.waitForExistence(timeout: LiveTiming.launch),
                "After a relaunch the thread did not come back; the app shows: \(app.debugDescription)")
            XCTAssertFalse(app.buttons["Sign in"].exists, "The relaunch asked to sign in again: the session was lost.")
            app.endLiveTest()
        }
        let after = try await server.get("/api/chat/conversations")
        let listed = (after.json as? [String: Any])?["conversations"] as? [[String: Any]] ?? []
        XCTAssertEqual(listed.count, 1, "The server does not list the one thread the app opened.")
        if let groupID {
            XCTAssertEqual(
                listed.first?["group_id"] as? String, groupID, "The thread the app opened is not the member's room.")
        } else {
            XCTAssertEqual(
                listed.first?["personal"] as? Bool, true, "The thread the app opened is not the personal one.")
        }
    }

    /// The strip and the week raise the day the server calls today, in the athlete's time zone,
    /// on a device whose own clock is on another day, and the week lists the seven days of the
    /// athlete's week, or, when the plan does not cover it, says so once over the days it lists.
    func testTodayAndTheWeekRaiseTheServersToday() async throws {
        let account = try LiveAccount.of(.athlete)
        let server = try await liveSession()
        let calendar = try await server.get("/api/me/training-plan")
        let today = try XCTUnwrap((calendar.json as? [String: Any])?["today"] as? String, "The plan read has no today.")
        let todayLabel = try Self.weekRowPrefix(civil: today) + ", Today"
        let zone = try XCTUnwrap(
            Self.zonesAhead.first { Self.civilDate(.now, in: $0) != today },
            "No candidate time zone has a date other than the server's today.")

        await MainActor.run {
            let app = XCUIApplication.live()
            // The device runs on a day the server's today is not, so a week that followed the
            // device's clock would raise the wrong day.
            app.launchEnvironment["TZ"] = zone.identifier
            app.launchSignedOut()
            app.signIn(as: account)
            let strip = app.todayStrip.firstMatch
            XCTAssertTrue(strip.waitForExistence(timeout: LiveTiming.launch), "The Today strip is missing.")
            strip.tap()
            let week = app.buttons["Week"].firstMatch
            XCTAssertTrue(week.waitForExistence(timeout: LiveTiming.step), "The Today sheet has no Week option.")
            XCTAssertTrue(app.buttons["Today"].firstMatch.isSelected, "The sheet did not open on Today.")
            week.tap()
            let todayRow = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", todayLabel)).firstMatch
            XCTAssertTrue(
                todayRow.waitForExistence(timeout: LiveTiming.step),
                "The week does not raise the server's today (\(today)) as \"\(todayLabel)\"; it shows: \(app.debugDescription)"
            )
            let days = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "label MATCHES %@", "^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), .*"))
            let uncovered = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "label CONTAINS %@ OR label CONTAINS %@", "The plan says nothing for these days.",
                    "Ask Dravr for one in your thread.")
            ).firstMatch
            // A day holding a session is its row and the button that opens the session, both of which say
            // the date first, so the dates are counted and not the elements.
            let dates = Set(
                days.allElementsBoundByIndex.map { $0.label.split(separator: ", ").prefix(2).joined(separator: ", ") })
            XCTAssertTrue(
                dates.count == 7 || uncovered.exists,
                "The week lists neither its seven days nor the one empty state of a week the plan does not cover.")
            app.endLiveTest()
        }
    }

    /// Two zones 25 hours apart: at any instant, at least one of them is on a date the athlete's
    /// zone is not.
    private static let zonesAhead = ["Pacific/Kiritimati", "Pacific/Pago_Pago"].compactMap(TimeZone.init(identifier:))

    /// The civil date (YYYY-MM-DD) of `date` in `zone`.
    static func civilDate(_ date: Date, in zone: TimeZone) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = zone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// "Sunday, November 29": how a week row opens for the civil date `civil` (YYYY-MM-DD).
    static func weekRowPrefix(civil: String) throws -> String {
        let parts = civil.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else {
            throw LiveSuiteError.request("\(civil) is not a civil date")
        }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .gmt
        guard let date = gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else {
            throw LiveSuiteError.request("\(civil) is not a calendar day")
        }
        var style = Date.FormatStyle(
            date: .omitted, time: .omitted, locale: Locale(identifier: "en_US"), timeZone: .gmt)
        style = style.weekday(.wide).month(.wide).day()
        return date.formatted(style)
    }
}
