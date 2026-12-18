// ABOUTME: Tests the words of Today: the strip's line and sentence, the timeline rows, a session's facts and placements, the sync line.
// ABOUTME: Times are read in the account's zone, and every sentence is the catalogue's in the locale asked for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import DravrStrings
import Foundation
import Testing

@Suite("Today words")
struct TodayWordsTests {
    private let english = Locale(identifier: "en_US")
    private let french = Locale(identifier: "fr_FR")

    @Test("the strip names the session with its length after it, and where it lives above it")
    func stripOneSession() throws {
        let line = TodayWords.stripLine(try TodayFixture.response(), checkIn: nil, locale: english)
        #expect(line.overline == "Today · on Garmin Connect")
        #expect(line.title == "Threshold run")
        #expect(line.suffix == "1h 1m")
        #expect(line.spoken == "Today: Threshold run · 1h 1m · on Garmin Connect. Open Today.")
    }

    @Test("a session on no calendar leaves the strip's overline at the day alone")
    func stripUnplaced() throws {
        let unplaced = TodayFixture.session.replacing(
            try Regex(#""placements": \[[^\]]*\]"#), with: #""placements": []"#)
        let line = TodayWords.stripLine(
            try TodayFixture.response(TodayFixture.body(sessions: [unplaced])), checkIn: nil, locale: english)
        #expect(line.overline == "Today")
    }

    @Test("in the evening the strip says tomorrow and its weekday, the server having chosen the day")
    func stripTomorrow() throws {
        let response = try TodayFixture.response(
            TodayFixture.body(shows: "tomorrow", date: "2026-11-30", today: "2026-11-29"))
        let line = TodayWords.stripLine(response, checkIn: nil, locale: english)
        #expect(line.overline == "Tomorrow · Monday · on Garmin Connect")
        #expect(line.spoken == "Tomorrow, Monday: Threshold run · 1h 1m · on Garmin Connect. Open the plan.")
        #expect(TodayWords.dayHeading(response, locale: english) == "Tomorrow · Monday")
        #expect(TodayWords.dayHeading(try TodayFixture.response(), locale: english) == nil)
    }

    @Test("several sessions are counted, and a day with none says why")
    func stripOtherDays() throws {
        let two = try TodayFixture.response(TodayFixture.body(sessions: [TodayFixture.session, TodayFixture.session]))
        #expect(TodayWords.stripLine(two, checkIn: nil, locale: english).title == "2 sessions")
        let rest = try TodayFixture.response(TodayFixture.body(restDay: true, sessions: []))
        #expect(TodayWords.stripLine(rest, checkIn: nil, locale: french).title == "Repos")
        let none = try TodayFixture.response(TodayFixture.body(hasPlan: false, sessions: []))
        #expect(TodayWords.stripLine(none, checkIn: nil, locale: english).title == "No plan yet")
    }

    @Test("a status line keeps its sentence on screen and is spoken inside the strip's own sentence")
    func statusLine() {
        let failed = TodayWords.statusLine(L10n.Companion.Today.loadFailed, locale: english)
        #expect(failed.title == "Your plan couldn't be loaded.")
        #expect(failed.suffix == nil)
        #expect(failed.overline == nil)
        #expect(failed.spoken == "Today: Your plan couldn't be loaded. Open Today.")
        #expect(TodayWords.statusLine(L10n.Common.loading, locale: english).spoken == "Today: Loading. Open Today.")
    }

    @Test("a failed refresh is spoken beside the strip; a current sync says nothing there")
    func stripFailure() throws {
        let failed = try TodayFixture.response(TodayFixture.body(sync: TodayFixture.failedSync))
        #expect(TodayWords.stripAttention(failed, checkIn: nil, locale: english) == "Garmin Connect didn't sync")
        #expect(TodayWords.stripAttention(try TodayFixture.response(), checkIn: nil, locale: english) == nil)
    }

    @Test(
        "the timeline rows keep the server's order, mark what is done and what is to come, and time in the account's zone"
    )
    func rows() throws {
        let rows = TodayWords.rows(try TodayFixture.response(), checkIn: nil, locale: english)
        try #require(rows.count == 4)
        #expect(rows.map(\.text) == ["Check-in", "Marc updated your plan", "Threshold run", "Morning ride · 1h"])
        #expect(rows.map(\.marker) == [.noted, .noted, .upcoming, .done])
        #expect(rows.map(\.time) == ["8:00\u{202F}AM", "8:41\u{202F}AM", nil, "7:05\u{202F}AM"])
        #expect(rows[2].spoken == "Coming up: Threshold run · 1h 1m")
        #expect(rows[3].spoken == "Done: Morning ride · 1h")
        #expect(rows.map(\.id) == [0, 1, 2, 3])
    }

    @Test("a publish whose coach is gone names the human coach, and an unknown entry leaves no row")
    func unnamedAndUnknown() throws {
        let timeline = """
            [{"kind": "plan_published", "at": "2026-11-29T13:41:00+00:00", "coach": null},
             {"kind": "debrief", "at": "2026-11-29T20:00:00+00:00"}, {"kind": "session", "position": 7}]
            """
        let rows = TodayWords.rows(
            try TodayFixture.response(TodayFixture.body(timeline: timeline)), checkIn: nil, locale: english)
        #expect(rows.map(\.text) == ["Your human coach updated your plan"])
    }

    @Test("a session's facts are its length then its intensity, and its placements say since when")
    func sessionFacts() throws {
        let response = try TodayFixture.response()
        let session = try #require(response.sessions.first)
        #expect(TodayWords.facts(session, locale: english) == "1h 1m · Z4")
        #expect(
            TodayWords.placements(session, in: response, locale: english) == ["On Garmin Connect since 8:42\u{202F}AM"])
    }

    @Test("a placement written on an earlier day names its weekday, and a session on no calendar says so")
    func placementDays() throws {
        let earlier = TodayFixture.session.replacing("2026-11-29T13:42:00+00:00", with: "2026-11-27T13:42:00+00:00")
        let response = try TodayFixture.response(TodayFixture.body(sessions: [earlier]))
        let earlierSession = try #require(response.sessions.first)
        let line = try #require(TodayWords.placements(earlierSession, in: response, locale: english).first)
        #expect(line.hasPrefix("On Garmin Connect since Fri"))
        let bare = TodayFixture.session.replacing(try Regex(#""placements": \[[^\]]*\]"#), with: #""placements": []"#)
        let unplaced = try TodayFixture.response(TodayFixture.body(sessions: [bare]))
        let bareSession = try #require(unplaced.sessions.first)
        #expect(TodayWords.placements(bareSession, in: unplaced, locale: english) == ["Not on a calendar yet"])
    }

    @Test("the chart is spoken as its steps in order, a set under its count")
    func structure() throws {
        let session = try #require(TodayFixture.response().sessions.first)
        #expect(
            TodayWords.structure(session, locale: english)
                == "Structure: Warm-up · 15m · Z2, 3 × Interval · 8m · Threshold, Recovery · 4m · Z1, and Cool-down · 10m · Z1"
        )
    }

    @Test("the sync line is the failure when there is one, else when data last arrived, else nothing")
    func syncLine() throws {
        let failedResponse = try TodayFixture.response(TodayFixture.body(sync: TodayFixture.failedSync))
        let failed = try #require(TodayWords.syncLine(failedResponse, locale: english))
        #expect(failed.tone == .failed)
        #expect(failed.text.hasPrefix("Garmin Connect couldn't refresh. Last synced Sat"))
        let never =
            #"{"as_of": null, "failure": {"provider": "garmin", "provider_name": "Garmin Connect", "failed_at": "2026-11-29T13:30:00+00:00", "last_synced_at": null}}"#
        #expect(
            TodayWords.syncLine(try TodayFixture.response(TodayFixture.body(sync: never)), locale: english)?.text
                == "Garmin Connect couldn't refresh, and nothing has synced from it yet.")
        let currentResponse = try TodayFixture.response()
        let current = try #require(TodayWords.syncLine(currentResponse, locale: english))
        #expect(current.text == "Last synced: 8:30\u{202F}AM")
        #expect(current.tone == .current)
        let silent = TodayFixture.body(sync: #"{"as_of": null, "failure": null}"#)
        #expect(TodayWords.syncLine(try TodayFixture.response(silent), locale: english) == nil)
    }
}
