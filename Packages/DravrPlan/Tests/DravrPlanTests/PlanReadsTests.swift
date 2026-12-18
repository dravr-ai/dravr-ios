// ABOUTME: Tests the readings the Today strip and the Today and Week sheets render from.
// ABOUTME: What a date holds, the planned and recorded sides of a day, the week and today, on captured bodies.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Testing

private func day(_ text: String) throws -> CivilDate {
    try #require(CivilDate(text))
}

@Suite("What the plan holds on a date")
struct PlanDayLookupTests {
    /// The captured week.
    private func captured() throws -> [PlanWeek] {
        [try Fixture.decode(PlanWeek.self, from: try Fixture.capturedWeek())]
    }

    /// The captured week with entries no capture holds, written to the server's `DayCard`: a
    /// rest entry on Monday, a second session on Saturday, and on Sunday a rest entry beside an
    /// optional session.
    private func extended() throws -> [PlanWeek] {
        let added = [
            #"{"date": "2026-11-23", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}"#,
            #"{"date": "2026-11-28", "sport": "strength", "workout": "Max strength", "duration_min": 40, "intensity": "heavy", "rest": false, "position": 1}"#,
            #"{"date": "2026-11-29", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}"#,
            #"{"date": "2026-11-29", "sport": "mobility", "workout": "Optional mobility", "duration_min": 20, "intensity": "easy", "rest": false, "position": 1}"#,
        ]
        return [try Fixture.decode(PlanWeek.self, from: try Fixture.capturedWeek(adding: added))]
    }

    @Test("a captured session date holds that session")
    func session() throws {
        let lookup = PlanDayLookup(weeks: try captured(), on: try day("2026-11-28"))
        guard case .sessions(let entries, let week) = lookup else {
            Issue.record("expected sessions, got \(lookup)")
            return
        }
        #expect(entries.map(\.workout) == ["Long run, 90 min"])
        #expect(lookup.sessions.map(\.position) == [0])
        #expect(week.weekStart.text == "2026-11-23")
        #expect(lookup.week == week)
    }

    @Test(
        "a date the captured week leaves out is uncovered, never rest",
        arguments: ["2026-11-23", "2026-11-25", "2026-11-27", "2026-11-29", "2026-11-30"])
    func uncovered(date: String) throws {
        // The seeder wrote training days only: the week's other days are absent from the wire.
        let lookup = PlanDayLookup(weeks: try captured(), on: try day(date))
        #expect(lookup == .uncovered)
        #expect(lookup.entries.isEmpty)
        #expect(lookup.week == nil)
    }

    @Test("a date with two sessions lists both, in their order")
    func twoSessions() throws {
        let lookup = PlanDayLookup(weeks: try extended(), on: try day("2026-11-28"))
        #expect(lookup.sessions.map(\.workout) == ["Long run, 90 min", "Max strength"])
        #expect(lookup.sessions.map(\.position) == [0, 1])
        #expect(Set(lookup.sessions.map(\.id)).count == 2)
    }

    @Test("a date holding only its rest entry is rest")
    func rest() throws {
        let lookup = PlanDayLookup(weeks: try extended(), on: try day("2026-11-23"))
        guard case .rest(let entries, _) = lookup else {
            Issue.record("expected rest, got \(lookup)")
            return
        }
        #expect(entries.count == 1)
        #expect(lookup.sessions.isEmpty)
    }

    @Test("a rest entry beside an optional session is a day with a session, rest entry kept")
    func restBesideSession() throws {
        let lookup = PlanDayLookup(weeks: try extended(), on: try day("2026-11-29"))
        #expect(lookup.entries.map(\.isRest) == [true, false])
        #expect(lookup.sessions.map(\.workout) == ["Optional mobility"])
        if case .sessions = lookup {
        } else {
            Issue.record("expected sessions, got \(lookup)")
        }
    }

    @Test("no week at all covers nothing")
    func noWeeks() throws {
        #expect(PlanDayLookup(weeks: [], on: try day("2026-11-28")) == .uncovered)
    }
}

@Suite("A calendar day")
struct CalendarDayTests {
    /// The captured week's calendar, with the coached athlete's captured workouts of those days.
    private func withWorkouts() throws -> CalendarResponse {
        try Fixture.decode(CalendarResponse.self, from: try Fixture.capturedWeekWithWorkouts())
    }

    @Test("today with a plan: the planned session beside the recorded workout")
    func plannedAndRecorded() throws {
        let calendar = try withWorkouts()
        let today = calendar.day(on: calendar.today)
        #expect(today.isToday)
        #expect(!today.isBeforeHistory)
        #expect(today.plan?.sessions.map(\.workout) == ["Long run, 90 min"])
        #expect(today.activities.map(\.providerActivityID) == ["3938018352187198758"])
    }

    @Test("a workout on a day the plan does not cover is still the day's")
    func recordedOnUncovered() throws {
        let wednesday = try withWorkouts().day(on: try day("2026-11-25"))
        #expect(wednesday.plan == .uncovered)
        #expect(wednesday.activities.count == 1)
        #expect(!wednesday.isToday)
    }

    @Test("the captured week: its sessions on their days, nothing recorded, the rest uncovered")
    func capturedWeek() throws {
        let calendar = try Fixture.decode(
            CalendarResponse.self, from: try Fixture.capture("planathlete.calendar-this-week"))
        let days = calendar.days
        #expect(days.map(\.date.description) == (23...29).map { "2026-11-\($0)" })
        #expect(days.map { $0.plan?.sessions.count ?? -1 } == [0, 1, 0, 1, 0, 1, 0])
        #expect(
            days.filter { $0.plan == .uncovered }.map(\.date.description) == [
                "2026-11-23", "2026-11-25", "2026-11-27", "2026-11-29",
            ])
        #expect(days.allSatisfy { $0.activities.isEmpty })
    }

    @Test("the week after the captured one is uncovered from Monday to Sunday")
    func nextWeek() throws {
        let calendar = try Fixture.decode(
            CalendarResponse.self, from: try Fixture.capture("planathlete.calendar-next-week"))
        #expect(calendar.days.count == 7)
        #expect(calendar.days.allSatisfy { $0.plan == .uncovered && !$0.isToday })
    }

    @Test("with no active plan a day has no plan side, and its workouts in order")
    func noPlan() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        let thursday = calendar.day(on: try day("2026-11-26"))
        #expect(thursday.plan == nil)
        #expect(thursday.activities.map(\.name) == ["Functional Fitness #19", "Lap Session #20"])
    }

    @Test("a plan that says nothing about the span leaves every day uncovered")
    func planSaysNothing() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("athlete.calendar"))
        #expect(calendar.days.allSatisfy { $0.plan == .uncovered })
    }

    @Test("a day before the history the server holds is unknown, not empty")
    func beforeHistory() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        #expect(calendar.day(on: try day("2026-06-01")).isBeforeHistory)
        #expect(!calendar.day(on: try day("2026-06-02")).isBeforeHistory)
    }

    @Test("the answer's days run from its first to its last, both included")
    func days() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        let days = calendar.days
        #expect(days.count == 14)
        #expect(days.first?.date.description == "2026-11-23")
        #expect(days.last?.date.description == "2026-12-06")
        #expect(days.filter(\.isToday).map(\.date.description) == ["2026-11-28"])
        #expect(days.flatMap(\.activities).count == calendar.activities.count)
    }
}

@Suite("Plan snapshot")
struct PlanSnapshotTests {
    private func snapshot() throws -> PlanSnapshot {
        PlanSnapshot(
            season: try Fixture.decode(
                TrainingPlanResponse.self, from: try Fixture.capture("planathlete.training-plan")
            ).plan,
            calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capturedWeekWithWorkouts()))
    }

    @Test("today is the server's, and its day sits in the week with its session and its workout")
    func today() throws {
        let snapshot = try snapshot()
        #expect(snapshot.today.description == "2026-11-28")
        let day = try #require(snapshot.week.first { $0.date == snapshot.today })
        #expect(day.plan?.sessions.map(\.workout) == ["Long run, 90 min"])
        #expect(day.activities.count == 1)
    }

    @Test("the week runs Monday to Sunday around today, planned and recorded side by side")
    func week() throws {
        let week = try snapshot().week
        #expect(week.map(\.date.description) == (23...29).map { "2026-11-\($0)" })
        #expect(week.map { $0.plan?.sessions.count ?? -1 } == [0, 1, 0, 1, 0, 1, 0])
        #expect(week.map(\.activities.count) == [1, 1, 1, 1, 1, 1, 0])
        #expect(week.filter(\.isToday).count == 1)
    }

    @Test("the plan's week is the one starting on the week's Monday, and a season without phases has no current phase")
    func current() throws {
        let snapshot = try snapshot()
        #expect(snapshot.planWeek?.weekStart.text == "2026-11-23")
        #expect(snapshot.planWeek?.focus == "Aerobic base")
        #expect(snapshot.isThisWeek)
        #expect(snapshot.currentPhase == nil)
    }

    @Test("the current phase is the one the server marks")
    func currentPhase() throws {
        let snapshot = PlanSnapshot(
            season: try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("athlete.training-plan"))
                .plan,
            calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("athlete.calendar")))
        #expect(snapshot.currentPhase?.kind == .taper)
        #expect(snapshot.planWeek == nil)
    }

    @Test("with no plan nothing is current and every day has only its workouts")
    func noPlan() throws {
        let snapshot = PlanSnapshot(
            season: try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("training-plan")).plan,
            calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar")))
        #expect(snapshot.season == nil)
        #expect(snapshot.planWeek == nil)
        #expect(snapshot.currentPhase == nil)
        #expect(snapshot.week.allSatisfy { $0.plan == nil })
        #expect(snapshot.week.map(\.activities.count) == [0, 0, 1, 2, 0, 0, 0])
    }

    @Test("a week with no plan lists only the days with a workout, and today, each with no note")
    func noPlanRows() throws {
        let snapshot = PlanSnapshot(
            season: try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("training-plan")).plan,
            calendar: try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar")))
        #expect(snapshot.weekPlan == .noPlan)
        #expect(snapshot.recordedDays.map(\.date.description) == ["2026-11-25", "2026-11-26", "2026-11-28"])
        #expect(snapshot.recordedDays.map(\.activities.count) == [1, 2, 0], "today is listed with nothing recorded")
        for day in snapshot.week {
            #expect(PlanWords.dayNote(DayPlan(day), in: snapshot.weekPlan) == nil)
        }
    }

    @Test("the week shown is the one the calendar was read for, which need not hold today")
    func anotherWeek() throws {
        var body = try Fixture.capture("planathlete.calendar-next-week")
        body = try Fixture.replacing(key: "history_start", in: body, with: "2026-12-01")
        let season = try Fixture.decode(
            TrainingPlanResponse.self, from: try Fixture.capture("planathlete.training-plan"))
        let snapshot = PlanSnapshot(
            season: season.plan, calendar: try Fixture.decode(CalendarResponse.self, from: body))
        let monday = try day("2026-11-30")
        #expect(snapshot.weekSpan.first == monday)
        #expect(snapshot.week.map(\.date) == (0..<7).map { monday.adding(days: $0) })
        #expect(!snapshot.isThisWeek)
        #expect(snapshot.week.allSatisfy { !$0.isToday })
        #expect(snapshot.planWeek == nil)
        #expect(snapshot.weekPlan == .silent)
        #expect(snapshot.reachesBeforeHistory, "Monday the 30th is before a history starting on Tuesday")
        #expect(snapshot.recordedDays.isEmpty, "a week without today and without workouts lists no day")
    }
}
