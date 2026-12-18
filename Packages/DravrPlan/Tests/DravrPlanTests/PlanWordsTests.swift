// ABOUTME: Tests the Today words: a session's line and facts, a step's figure in each of its four shapes, a day's note.
// ABOUTME: Resolves the catalogue in English and French, so a missing key or a separator typed in Swift fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import DravrStrings
import Foundation
import Testing

private let english = Locale(identifier: "en_US")
private let french = Locale(identifier: "fr_FR")

private func step(_ fields: String) throws -> PlanStep {
    try Fixture.decode(PlanStep.self, from: #"{"label": "Interval", "repeat": 1, \#(fields)}"#)
}

private func entry(_ fields: String) throws -> PlanDay {
    try Fixture.decode(
        PlanDay.self,
        from:
            #"{"date": "2026-11-28", "sport": "run", "workout": "Threshold", "rest": false, "position": 0, \#(fields)}"#
    )
}

private func activity() throws -> HomeActivity {
    try Fixture.decode(
        HomeActivity.self,
        from: """
            {"id": "1", "provider": "strava", "name": "Morning Run", "sport_type": "run",
             "start_date": "2026-11-28T13:05:00Z", "duration_seconds": 3120, "distance_meters": 10000.0,
             "elevation_gain_meters": null, "has_gps": true, "summary_polyline": null, "attribution": null}
            """)
}

@Suite("Today words")
struct PlanWordsTests {
    @Test("a session's line is its title and its length, joined by the catalogue's template")
    func sessionLine() throws {
        let day = try entry(#""duration_min": 61, "intensity": "Z4""#)
        #expect(PlanWords.sessionLine(day, locale: english) == "Threshold · 1h 1m")
        let untimed = try entry(#""intensity": "Z4""#)
        #expect(PlanWords.sessionLine(untimed, locale: english) == "Threshold")
    }

    @Test("a session's facts are its length then its intensity, each only when the day gives it")
    func detail() throws {
        #expect(PlanWords.detail(try entry(#""duration_min": 50, "intensity": "Z2""#), locale: english) == "50m · Z2")
        #expect(PlanWords.detail(try entry(#""duration_min": 50, "intensity": """#), locale: english) == "50m")
        #expect(PlanWords.detail(try entry(#""intensity": "Z2""#), locale: english) == "Z2")
        #expect(PlanWords.detail(try entry(#""intensity": """#), locale: english) == nil)
    }

    @Test("a step's figure: length and zone, distance and zone, zone alone, and nothing for a step with none")
    func figure() throws {
        #expect(
            PlanWords.figure(try step(#""duration_seconds": 480, "target_zone": "Threshold""#), locale: english)
                == "8m · Threshold")
        #expect(
            PlanWords.figure(
                try step(#""duration_seconds": 0, "distance_meters": 5000, "target_zone": "Z2""#), locale: french)
                == "5\u{202F}km · Z2")
        #expect(PlanWords.figure(try step(#""duration_seconds": 0, "target_zone": "Z1""#), locale: english) == "Z1")
        #expect(PlanWords.figure(try step(#""duration_seconds": 0, "target_zone": """#), locale: english) == nil)
    }

    @Test("a step's line is its label, then its figure when it has one")
    func stepLine() throws {
        let timed = try step(#""duration_seconds": 240, "target_zone": "Z1""#)
        #expect(PlanWords.stepLine(timed, locale: english) == "Interval · 4m · Z1")
        let bare = try step(#""duration_seconds": 0, "target_zone": """#)
        #expect(PlanWords.stepLine(bare, locale: english) == "Interval")
    }

    @Test("a recorded workout reads its name and length, and VoiceOver hears that it is done")
    func activityWords() throws {
        let run = try activity()
        #expect(PlanWords.activityLine(run, locale: english) == "Morning Run · 52m")
        #expect(PlanWords.doneSentence(run, locale: english) == "Done: Morning Run · 52m")
        #expect(PlanWords.startTime(run, locale: english, timeZone: .gmt) == "1:05\u{202F}PM")
    }

    @Test("a day without a session has its note; a day with sessions has none")
    func dayNote() throws {
        func resolved(_ plan: TodayPlan) -> String? {
            PlanWords.note(for: plan).map { PlanWords.resolve($0, locale: english) }
        }
        #expect(resolved(.noPlan) == "No plan yet")
        #expect(resolved(.nothingPlanned) == "Nothing planned")
        #expect(resolved(.rest) == "Rest")
        #expect(resolved(try TodayFixture.response().plan) == nil)
    }

    @Test("a week row repeats no note the week already states")
    func weekRowNote() throws {
        func resolved(_ plan: DayPlan, _ week: WeekPlan) -> String? {
            PlanWords.dayNote(plan, in: week).map { PlanWords.resolve($0, locale: english) }
        }
        #expect(resolved(.rest, .covered) == "Rest")
        #expect(resolved(.uncovered, .covered) == "Nothing planned")
        #expect(resolved(.noPlan, .noPlan) == nil)
        #expect(resolved(.uncovered, .silent) == nil)
        #expect(resolved(.sessions([try entry(#""intensity": "Z2""#)]), .covered) == nil)
    }

    @Test("a week the plan does not cover says why once, and where to ask for a plan when there is none")
    func emptyWeek() throws {
        func resolved(_ week: WeekPlan, _ locale: Locale = english) -> [String]? {
            PlanWords.emptyWeek(week).map {
                [PlanWords.resolve($0.title, locale: locale), PlanWords.resolve($0.message, locale: locale)]
            }
        }
        #expect(resolved(.noPlan) == ["No plan yet", "Ask Dravr for one in your thread."])
        #expect(resolved(.silent) == ["Nothing planned", "The plan says nothing for these days."])
        #expect(resolved(.noPlan, french) == ["Pas encore de plan", "Demande-en un à Dravr dans ton fil."])
        #expect(resolved(.covered) == nil)
        #expect(PlanWords.resolve(PlanWords.nothingRecorded, locale: english) == "Nothing recorded yet")
    }

    @Test("a week reaching before the server's workout history says so once, naming the first day it keeps")
    func history() throws {
        func snapshot(historyStart: String) throws -> PlanSnapshot {
            let body = try Fixture.replacing(
                key: "history_start", in: try Fixture.capture("calendar"), with: historyStart)
            return PlanSnapshot(season: nil, calendar: try Fixture.decode(CalendarResponse.self, from: body))
        }
        #expect(
            PlanWords.historyLine(try snapshot(historyStart: "2026-11-24"), locale: english)
                == "Dravr has no activities synced before November 24.")
        #expect(
            PlanWords.historyLine(try snapshot(historyStart: "2026-11-24"), locale: french)
                == "Dravr n'a aucune activité synchronisée avant le 24 novembre.")
        #expect(PlanWords.historyLine(try snapshot(historyStart: "2026-11-23"), locale: english) == nil)
        #expect(PlanWords.historyLine(try snapshot(historyStart: "2026-06-02"), locale: english) == nil)
    }

    @Test("a week's heading names this week, the next and the last, and gives any other its days")
    func weekTitle() throws {
        let today = try #require(CivilDate("2026-11-28"))
        func title(_ monday: String, _ locale: Locale = english) throws -> String {
            PlanWords.weekTitle(.week(containing: try #require(CivilDate(monday))), today: today, locale: locale)
        }
        #expect(try title("2026-11-23").hasPrefix("This week · Nov 23"))
        #expect(try title("2026-11-30").hasPrefix("Next week · Nov 30"))
        #expect(try title("2026-11-16").hasPrefix("Last week · Nov 16"))
        let later = CalendarSpan.week(containing: try #require(CivilDate("2026-12-07")))
        #expect(try title("2026-12-07") == PlanFormat.span(later, locale: english))
        #expect(try title("2026-11-30", french).hasPrefix("Semaine prochaine · "))
    }
}
