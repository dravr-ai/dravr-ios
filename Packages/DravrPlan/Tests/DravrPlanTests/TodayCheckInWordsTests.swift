// ABOUTME: Tests how Today words the day's check-in from its own state: the row waiting, answered or not sent, and the strip's mark.
// ABOUTME: A row opens the check-in only while the athlete can answer or change it; the strip marks it only on a day that asks it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@Suite("Today's check-in words")
struct TodayCheckInWordsTests {
    private let english = Locale(identifier: "en_US")
    private let french = Locale(identifier: "fr_FR")
    /// 08:12 in Toronto, the fixture's zone, on the fixture's day.
    private let answeredAt = Date(timeIntervalSince1970: 1_795_957_920)

    /// The fixture's day without its check-in: a weekday the athlete's cadence does not ask on.
    private static let unasked = """
        [{"kind": "session", "position": 0}]
        """

    private func checkInRow(_ state: TodayCheckIn?, locale: Locale? = nil) throws -> TodayRow {
        let rows = TodayWords.rows(try TodayFixture.response(), checkIn: state, locale: locale ?? english)
        return try #require(rows.first)
    }

    @Test("a check-in waiting for the athlete asks to be answered at the hour it is due from, and opens")
    func waitingRow() throws {
        let row = try checkInRow(.waiting)
        #expect(row.text == "Answer today's check-in")
        #expect(row.time == "8:00\u{202F}AM")
        #expect(row.marker == .upcoming)
        #expect(row.spoken == "Answer today's check-in")
        #expect(row.opensCheckIn)
        #expect(row.hint == nil)
        #expect(try checkInRow(.waiting, locale: french).text == "Réponds au check-in du jour")
    }

    @Test("an answer still open to change says when it was given, done, and opens to change it")
    func answeredChangeable() throws {
        let row = try checkInRow(.answered(given: answeredAt, changeableUntil: answeredAt.addingTimeInterval(900)))
        #expect(row.text == "Check-in answered")
        #expect(row.time == "8:12\u{202F}AM")
        #expect(row.marker == .done)
        #expect(row.opensCheckIn)
        #expect(row.hint == "Edit your check-in answer")
    }

    @Test("an answer past its window, or given on a chat app, is done and opens nothing")
    func answeredClosed() throws {
        let row = try checkInRow(.answered(given: answeredAt, changeableUntil: nil))
        #expect(row.text == "Check-in answered")
        #expect(row.time == "8:12\u{202F}AM")
        #expect(row.marker == .done)
        #expect(!row.opensCheckIn)
        #expect(row.hint == nil)
    }

    @Test("an answer kept on the phone says it is not sent, claims no check, and opens to change it")
    func unsentRow() throws {
        let row = try checkInRow(.unsent(given: answeredAt))
        #expect(row.text == "Check-in answered, not sent yet")
        #expect(row.time == "8:12\u{202F}AM")
        #expect(row.marker == .noted)
        #expect(row.opensCheckIn)
        #expect(row.hint == "Edit your check-in answer")
    }

    @Test("with no state for the day, the row says only that the check-in is asked, and opens nothing")
    func unknownRow() throws {
        let row = try checkInRow(nil)
        #expect(row.text == "Check-in")
        #expect(row.time == "8:00\u{202F}AM")
        #expect(row.marker == .noted)
        #expect(!row.opensCheckIn)
    }

    @Test("the check-in's row opens it, a session's row opens the session, and the others open nothing")
    func whatEachRowOpens() throws {
        let response = try TodayFixture.response()
        let rows = TodayWords.rows(response, checkIn: .waiting, locale: english)
        #expect(rows.map(\.opensCheckIn) == [true, false, false, false])
        #expect(rows.compactMap(\.session) == response.sessions)
    }

    @Test("a waiting check-in takes the overline's place, and is spoken after the strip's sentence")
    func stripWaiting() throws {
        let response = try TodayFixture.response()
        let line = TodayWords.stripLine(response, checkIn: .waiting, locale: english)
        #expect(line.overline == "Today · check-in to answer")
        #expect(line.title == "Threshold run")
        #expect(line.spoken == "Today: Threshold run · 1h 1m · on Garmin Connect. Open Today.")
        #expect(TodayWords.checkInWaits(response, checkIn: .waiting))
        #expect(TodayWords.stripAttention(response, checkIn: .waiting, locale: english) == "Check-in to answer")
        let rest = try TodayFixture.response(TodayFixture.body(restDay: true, sessions: []))
        #expect(
            TodayWords.stripLine(rest, checkIn: .waiting, locale: french).overline == "Aujourd'hui · check-in à remplir"
        )
    }

    @Test("a waiting check-in and a failed refresh are both spoken")
    func stripWaitingAndFailed() throws {
        let failed = try TodayFixture.response(TodayFixture.body(sync: TodayFixture.failedSync))
        #expect(
            TodayWords.stripAttention(failed, checkIn: .waiting, locale: english)
                == "Check-in to answer and Garmin Connect didn't sync")
    }

    @Test("an answered check-in leaves the strip as it is")
    func stripAnswered() throws {
        let response = try TodayFixture.response()
        let answered = TodayCheckIn.answered(given: answeredAt, changeableUntil: nil)
        #expect(
            TodayWords.stripLine(response, checkIn: answered, locale: english).overline == "Today · on Garmin Connect")
        #expect(!TodayWords.checkInWaits(response, checkIn: answered))
        #expect(!TodayWords.checkInWaits(response, checkIn: .unsent(given: answeredAt)))
        #expect(TodayWords.stripAttention(response, checkIn: answered, locale: english) == nil)
    }

    @Test("a day the cadence does not ask a check-in on is never marked, whatever the check-in's state")
    func stripUnasked() throws {
        let response = try TodayFixture.response(TodayFixture.body(timeline: Self.unasked))
        #expect(!TodayWords.checkInWaits(response, checkIn: .waiting))
        #expect(
            TodayWords.stripLine(response, checkIn: .waiting, locale: english).overline == "Today · on Garmin Connect")
        #expect(TodayWords.stripAttention(response, checkIn: .waiting, locale: english) == nil)
        let opening = TodayWords.rows(response, checkIn: .waiting, locale: english).filter(\.opensCheckIn)
        #expect(opening.isEmpty)
    }
}
