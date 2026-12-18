// ABOUTME: Tests how far the Week view pages: back to the history's first week, on to the plan's last, this week alone with no plan.
// ABOUTME: And the Monday a plan card's held-back weeks start on, on captured bodies and cards written to the server's shape.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Testing

private func day(_ text: String) throws -> CivilDate {
    try #require(CivilDate(text))
}

/// A card in the server's shape: `weeks` by their Mondays, `deferred` held back, and the season's
/// end when given.
private func card(weeks: [String], deferred: Int, seasonEnd: String? = nil) throws -> PlanCard {
    let goal = #"{"name": "Parkrun PB", "date": "2027-01-23", "discipline": "run_5k", "priority": "A"}"#
    let written = weeks.map { #"{"week_start": "\#($0)", "focus": "Base", "current": false, "days": []}"# }
    let end = seasonEnd.map { #""season_end": "\#($0)","# } ?? ""
    return try Fixture.decode(
        PlanCard.self,
        from: """
            {"goal_race": \(goal), \(end) "phases": [], "weeks": [\(written.joined(separator: ","))],
             "weeks_deferred": \(deferred)}
            """)
}

/// The captured week of 2026-11-23 (today the 28th), with its history starting on `historyStart`.
private func snapshot(season: PlanCard?, historyStart: String = "2026-06-02") throws -> PlanSnapshot {
    let body = try Fixture.replacing(
        key: "history_start", in: try Fixture.capture("planathlete.calendar-this-week"), with: historyStart)
    return PlanSnapshot(season: season, calendar: try Fixture.decode(CalendarResponse.self, from: body))
}

@Suite("Week paging")
struct WeekPagingTests {
    @Test("back to the week the history starts in, and no further")
    func back() throws {
        let paging = try snapshot(season: nil, historyStart: "2026-11-11").paging
        #expect(paging.earliest == (try day("2026-11-09")))
        #expect(paging.previous(of: try day("2026-11-23")) == (try day("2026-11-16")))
        #expect(paging.previous(of: try day("2026-11-16")) == (try day("2026-11-09")))
        #expect(paging.previous(of: try day("2026-11-09")) == nil)
    }

    @Test("with no plan, this week is the last; a history starting later than today never moves it")
    func noPlan() throws {
        let paging = try snapshot(season: nil, historyStart: "2026-12-01").paging
        #expect(paging.thisWeek == (try day("2026-11-23")))
        #expect(paging.earliest == paging.thisWeek)
        #expect(paging.latest == paging.thisWeek)
        #expect(paging.next(of: paging.thisWeek) == nil)
        #expect(paging.previous(of: paging.thisWeek) == nil)
    }

    @Test("a plan pages to next week at least, to its last written week, or to its season's last week")
    func plan() throws {
        #expect(try snapshot(season: card(weeks: ["2026-11-23"], deferred: 0)).paging.latest == (try day("2026-11-30")))
        let written = try snapshot(season: card(weeks: ["2026-11-23", "2026-11-30"], deferred: 4)).paging
        #expect(written.latest == (try day("2026-12-28")))
        #expect(written.next(of: try day("2026-12-21")) == (try day("2026-12-28")))
        #expect(written.next(of: try day("2026-12-28")) == nil)
        // The season ends on Sunday 2027-01-24: `season_end` is the Monday after it.
        let season = try snapshot(season: card(weeks: ["2026-11-23"], deferred: 1, seasonEnd: "2027-01-25")).paging
        #expect(season.latest == (try day("2027-01-18")))
    }

    @Test("the week shown is the one asked for, or the one holding today")
    func week() throws {
        let paging = try snapshot(season: nil).paging
        #expect(paging.week(nil) == (try day("2026-11-23")))
        #expect(paging.week(try day("2026-12-03")) == (try day("2026-11-30")))
    }

    @Test("a card's held-back weeks start the week after its last; a card holding none back opens none")
    func firstDeferredWeek() throws {
        let shown = ["2026-11-23", "2026-11-30"]
        #expect(try card(weeks: shown, deferred: 4).firstDeferredWeek == (try day("2026-12-07")))
        #expect(try card(weeks: ["2026-11-23", "2026-11-30"], deferred: 0).firstDeferredWeek == nil)
        #expect(try card(weeks: [], deferred: 0).firstDeferredWeek == nil)
        #expect(try card(weeks: ["soon"], deferred: 2).firstDeferredWeek == nil)
    }
}
