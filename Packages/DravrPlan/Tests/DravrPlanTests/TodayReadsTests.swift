// ABOUTME: Tests what the Today surfaces read off a snapshot: a day's planned side, the week's, a session's blocks.
// ABOUTME: Also the words for dates, spans and lengths, and that a civil date keeps its day whatever zone formats it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

private func day(_ text: String) throws -> CivilDate {
    try #require(CivilDate(text))
}

/// The captured week with the coached athlete's captured workouts of the same days.
private func snapshotWithWorkouts() throws -> PlanSnapshot {
    PlanSnapshot(
        season: try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("planathlete.training-plan"))
            .plan,
        calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capturedWeekWithWorkouts()))
}

/// One entry written to the server's `DayCard`, with the steps given.
private func session(steps: String, duration: Int? = nil) throws -> PlanDay {
    let minutes = duration.map { #""duration_min": \#($0), "# } ?? ""
    return try Fixture.decode(
        PlanDay.self,
        from: #"{"date": "2026-11-28", "sport": "ride", "workout": "Threshold", \#(minutes)"intensity": "Z4", "#
            + #""rest": false, "position": 0, "steps": \#(steps)}"#)
}

/// Warm-up, 3 x (8 min on, 4 min off), cool-down: the structure the canvas draws.
private let threshold = """
    [{"label": "Warm-up", "duration_seconds": 900, "target_zone": "Z2", "repeat": 1},
     {"label": "Interval", "duration_seconds": 480, "target_zone": "Threshold", "repeat": 3, "repeat_group": 1},
     {"label": "Recovery", "duration_seconds": 240, "target_zone": "Z1", "repeat": 3, "repeat_group": 1},
     {"label": "Cool-down", "duration_seconds": 600, "target_zone": "Z1", "repeat": 1}]
    """

@Suite("What a day and a week show")
struct DayPlanTests {
    @Test("a day's planned session, the rest entry dropped")
    func todaySession() throws {
        let snapshot = try snapshotWithWorkouts()
        let plan = DayPlan(try #require(snapshot.week.first { $0.date == snapshot.today }))
        #expect(plan.sessions.map(\.workout) == ["Long run, 90 min"])
    }

    @Test("a day the captured week says nothing about is uncovered, never rest")
    func uncovered() throws {
        let calendar = try snapshotWithWorkouts().calendar
        #expect(DayPlan(calendar.day(on: try day("2026-11-25"))) == .uncovered)
    }

    @Test("a date with only its rest entry is rest, and one with rest beside a session is that session")
    func rest() throws {
        let added = [
            #"{"date": "2026-11-23", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}"#,
            #"{"date": "2026-11-29", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}"#,
            #"{"date": "2026-11-29", "sport": "mobility", "workout": "Optional mobility", "duration_min": 20, "intensity": "easy", "rest": false, "position": 1}"#,
        ]
        let week = try Fixture.capturedWeek(adding: added)
        let body = try Fixture.capture("planathlete.calendar-this-week")
            .replacing(#/"plan_weeks"\s*:\s*\[[\s\S]*\]\s*,\s*"garmin/#, with: #""plan_weeks": [\#(week)], "garmin"#)
        let calendar = try Fixture.decode(CalendarResponse.self, from: body)
        let monday = calendar.day(on: try day("2026-11-23"))
        let sunday = calendar.day(on: try day("2026-11-29"))
        #expect(DayPlan(monday) == .rest)
        #expect(DayPlan(sunday).sessions.map(\.workout) == ["Optional mobility"])
        #expect(DayPlan(monday).sessions.isEmpty)
    }

    @Test("with no active plan a day has no plan, whatever was recorded on it")
    func noPlan() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        let thursday = calendar.day(on: try day("2026-11-26"))
        #expect(DayPlan(thursday) == .noPlan)
        #expect(thursday.activities.count == 2)
    }

    @Test("a week with sessions is covered; its span runs Monday to Sunday")
    func coveredWeek() throws {
        let snapshot = try snapshotWithWorkouts()
        #expect(snapshot.weekPlan == .covered)
        #expect(snapshot.weekSpan.first.description == "2026-11-23")
        #expect(snapshot.weekSpan.last.description == "2026-11-29")
    }

    @Test("a plan that says nothing about the week is silent; no plan at all is no plan")
    func silentAndNoPlan() throws {
        let silent = PlanSnapshot(
            season: try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("athlete.training-plan"))
                .plan,
            calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("athlete.calendar")))
        #expect(silent.weekPlan == .silent)
        let none = PlanSnapshot(
            season: nil, calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar")))
        #expect(none.weekPlan == .noPlan)
    }

    @Test("a week whose only entry is a rest day is covered: the plan said rest")
    func restOnlyWeek() throws {
        let body = try Fixture.replacing(
            key: "today", in: try Fixture.capture("planathlete.calendar-next-week"), with: "2026-12-01")
        let rest =
            #"{"week_start": "2026-11-30", "focus": "Recovery", "current": true, "days": [{"date": "2026-12-02", "#
            + #""sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}]}"#
        let calendar = try Fixture.decode(
            CalendarResponse.self,
            from: body.replacing(#/"plan_weeks"\s*:\s*\[\s*\]/#, with: #""plan_weeks": [\#(rest)]"#))
        #expect(PlanSnapshot(season: nil, calendar: calendar).weekPlan == .covered)
    }
}

@Suite("A session's structure")
struct SessionStructureTests {
    @Test("a set is put back together once, with its count, between the single steps")
    func blocks() throws {
        let blocks = try session(steps: threshold).blocks
        #expect(blocks.count == 3)
        guard case .single(let warmUp) = blocks[0], case .set(let repeats, let steps) = blocks[1],
            case .single(let coolDown) = blocks[2]
        else {
            Issue.record("expected single, set, single; got \(blocks)")
            return
        }
        #expect(warmUp.label == "Warm-up")
        #expect(repeats == 3)
        #expect(steps.map(\.label) == ["Interval", "Recovery"])
        #expect(coolDown.label == "Cool-down")
    }

    @Test("two adjacent sets with the same count stay apart when their groups differ")
    func adjacentSets() throws {
        let steps = """
            [{"label": "On", "duration_seconds": 60, "target_zone": "Z5", "repeat": 4, "repeat_group": 1},
             {"label": "Off", "duration_seconds": 60, "target_zone": "Z1", "repeat": 4, "repeat_group": 1},
             {"label": "On", "duration_seconds": 30, "target_zone": "Z6", "repeat": 4, "repeat_group": 2}]
            """
        let blocks = try session(steps: steps).blocks
        #expect(blocks.count == 2)
        guard case .set(_, let first) = blocks[0], case .set(_, let second) = blocks[1] else {
            Issue.record("expected two sets; got \(blocks)")
            return
        }
        #expect(first.count == 2)
        #expect(second.count == 1)
    }

    @Test("the steps' total counts every repetition, as the server sums it")
    func total() throws {
        // 15 min + 3 x (8 + 4) min + 10 min = 61 min.
        #expect(SessionStructure.totalSeconds(try session(steps: threshold).steps) == 61 * 60)
    }

    @Test("the stored minutes come first; without them the steps' total; with neither, nothing")
    func plannedSeconds() throws {
        #expect(try session(steps: threshold, duration: 57).plannedSeconds == 57 * 60)
        #expect(try session(steps: threshold).plannedSeconds == 61 * 60)
        let distanceOnly =
            #"[{"label": "Long run", "duration_seconds": 0, "distance_meters": 18000.0, "target_zone": "Z2", "repeat": 1}]"#
        #expect(try session(steps: distanceOnly).plannedSeconds == nil)
        #expect(try session(steps: "[]").plannedSeconds == nil)
        #expect(try session(steps: "[]").blocks.isEmpty)
    }
}

@Suite("Words for the plan's dates and figures")
struct PlanFormatTests {
    private let english = Locale(identifier: "en_US")
    private let french = Locale(identifier: "fr_FR")

    @Test(
        "a civil date keeps its weekday and day whatever zone the style or the device carries",
        arguments: ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Montreal", "Asia/Tokyo"])
    func zoneIndependent(zone: String) throws {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day()
        style.timeZone = try #require(TimeZone(identifier: zone))
        #expect(PlanFormat.date(try day("2026-11-28"), style, locale: english) == "Sat 28")
        #expect(PlanFormat.date(try day("2026-11-23"), .dateTime.weekday(.wide), locale: english) == "Monday")
    }

    @Test("the weekday and the day are the locale's own words")
    func localized() throws {
        let saturday = try day("2026-11-28")
        #expect(PlanFormat.date(saturday, .dateTime.weekday(.abbreviated), locale: french) == "sam.")
        #expect(PlanFormat.date(saturday, .dateTime.day(), locale: french) == "28")
    }

    @Test("a week's span names each end's day and the month, without the year")
    func span() throws {
        let span = CalendarSpan.week(containing: try day("2026-11-28"))
        #expect(PlanFormat.span(span, locale: english) == "Nov 23\u{2009}–\u{2009}29")
        let crossing = CalendarSpan.week(containing: try day("2026-12-01"))
        #expect(PlanFormat.span(crossing, locale: english) == "Nov 30\u{2009}–\u{2009}Dec 6")
    }

    @Test("a length is in hours and minutes, and a length under a minute keeps its seconds")
    func duration() {
        #expect(PlanFormat.duration(seconds: 5_400, locale: english) == "1h 30m")
        #expect(PlanFormat.duration(seconds: 480, locale: english) == "8m")
        #expect(PlanFormat.duration(seconds: 45, locale: english) == "45s")
    }

    @Test("a distance is in the locale's road unit")
    func distance() {
        #expect(PlanFormat.distance(meters: 18_000, locale: french) == "18\u{202F}km")
        #expect(PlanFormat.distance(meters: 18_000, locale: english).hasSuffix("mi"))
    }
}
