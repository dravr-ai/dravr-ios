// ABOUTME: Tests that the plan models decode the server's bodies: omitted keys, null keys, open vocabularies.
// ABOUTME: Every body is a live capture; a key no capture holds is decoded from an entry the test writes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@Suite("Training plan decoding")
struct TrainingPlanDecodingTests {
    @Test("decodes the captured season: race, phases, the current phase, no week")
    func season() throws {
        let response = try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("athlete.training-plan"))
        #expect(response.today.description == "2026-11-28")
        let plan = try #require(response.plan)
        #expect(plan.goalRace.name == "IM 70.3 Indian Wells")
        #expect(plan.goalRace.date.civil?.description == "2026-12-11")
        #expect(plan.goalRace.discipline == "triathlon")
        #expect(plan.goalRace.priority == .goal)
        #expect(plan.races.isEmpty)
        #expect(plan.seasonStart == nil)
        #expect(plan.seasonEnd == nil)
        #expect(plan.flavour == nil)
        #expect(plan.phases.map(\.kind) == [.specialty, .taper])
        #expect(plan.currentPhaseIndex == 1)
        #expect(plan.weeks.isEmpty)
        #expect(plan.weeksDeferred == 0)

        let phase = try #require(plan.currentPhase)
        #expect(phase.kind == .taper)
        #expect(phase.start.civil?.description == "2026-11-28")
        #expect(phase.end?.civil?.description == "2026-12-12")
        #expect(phase.weeks == 2)
        #expect(phase.purpose.isEmpty)
        #expect(phase.intent == "Build the aerobic engine the season stands on.")
        #expect(phase.targetHours == nil)
        #expect(phase.hardSessionsMax == nil)
        #expect(phase.current)
        #expect(!plan.phases[0].current)
    }

    @Test("no active plan is a null plan, not an error")
    func noPlan() throws {
        let response = try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("training-plan"))
        #expect(response.plan == nil)
        #expect(response.today.description == "2026-11-28")
    }

    @Test("a body without its plan key does not decode: it is broken, not an athlete with no plan")
    func missingPlanKey() throws {
        let body = try Fixture.capture("training-plan").replacing(#/"plan": null,/#, with: "")
        #expect(!body.contains("\"plan\""))
        #expect(throws: DecodingError.self) {
            try Fixture.decode(TrainingPlanResponse.self, from: body)
        }
    }

    @Test("decodes the captured season with a week and no phase list")
    func seasonWithWeek() throws {
        let response = try Fixture.decode(
            TrainingPlanResponse.self, from: try Fixture.capture("planathlete.training-plan"))
        #expect(response.today.description == "2026-11-28")
        let plan = try #require(response.plan)
        #expect(plan.goalRace.name == "Spring Half Marathon")
        #expect(plan.goalRace.date.civil?.description == "2027-03-28")
        #expect(plan.goalRace.discipline == "road")
        #expect(plan.goalRace.priority == .goal)
        #expect(plan.phases.isEmpty)
        #expect(plan.currentPhaseIndex == nil, "the server omits the key when the season lists no phase")
        #expect(plan.currentPhase == nil)
        #expect(plan.weeksDeferred == 0)
        #expect(plan.weeks.map(\.weekStart.text) == ["2026-11-23"])
        #expect(plan.weeks.first?.current == true)
        #expect(
            plan.weeks.first?.days.map(\.workout) == ["Steady run, 50 min", "Easy run, 40 min", "Long run, 90 min"])
    }

    @Test("a plan without its goal race does not decode")
    func missingGoalRace() throws {
        let body = try Fixture.capture("athlete.training-plan").replacing(#/"goal_race": \{[^}]*\},/#, with: "")
        #expect(!body.contains("goal_race"))
        #expect(throws: DecodingError.self) {
            try Fixture.decode(TrainingPlanResponse.self, from: body)
        }
    }

    @Test("a phase whose start is not a calendar day still decodes, and names no day")
    func oddPhaseStart() throws {
        let body = try Fixture.capture("athlete.training-plan").replacingOccurrences(
            of: #""start": "2026-11-14""#, with: #""start": "sometime""#)
        let plan = try #require(try Fixture.decode(TrainingPlanResponse.self, from: body).plan)
        let phase = try #require(plan.phases.first)
        #expect(phase.start.text == "sometime")
        #expect(phase.start.civil == nil)
    }

    @Test("a phase kind this build does not know keeps its spelling")
    func unknownPhaseKind() throws {
        let body = try Fixture.capture("athlete.training-plan").replacingOccurrences(
            of: #""kind": "specialty""#, with: #""kind": "microcycle""#)
        let plan = try #require(try Fixture.decode(TrainingPlanResponse.self, from: body).plan)
        #expect(plan.phases.first?.kind == PlanPhaseKind(rawValue: "microcycle"))
    }

    @Test("an index outside the phases names no current phase")
    func phaseIndexOutOfRange() throws {
        let body = try Fixture.capture("athlete.training-plan").replacingOccurrences(
            of: #""current_phase_index": 1"#, with: #""current_phase_index": 4"#)
        let plan = try #require(try Fixture.decode(TrainingPlanResponse.self, from: body).plan)
        #expect(plan.currentPhaseIndex == 4)
        #expect(plan.currentPhase == nil)
    }

    @Test("a body without today does not decode")
    func missingToday() {
        #expect(throws: DecodingError.self) {
            try Fixture.decode(TrainingPlanResponse.self, from: #"{"plan": null}"#)
        }
    }
}

@Suite("Plan day decoding")
struct PlanDayDecodingTests {
    /// The captured week, its days as the server sent them.
    private func week() throws -> PlanWeek {
        try Fixture.decode(PlanWeek.self, from: try Fixture.capturedWeek())
    }

    /// No capture holds a structured session: this one is written to the server's `DayCard`.
    private static let structuredEntry = """
        {
          "date": "2026-11-24", "sport": "run", "workout": "4 x 8 min threshold", "duration_min": 68,
          "intensity": "4x8min @ threshold", "rest": false,
          "steps": [
            {"label": "Warm-up", "duration_seconds": 900, "target_zone": "Z2", "repeat": 1},
            {"label": "Interval", "duration_seconds": 480, "target_zone": "Threshold", "repeat": 4,
             "repeat_group": 1, "note": "Cadence 90+ on the last one"},
            {"label": "Recovery", "duration_seconds": 240, "target_zone": "Z1", "repeat": 4, "repeat_group": 1},
            {"label": "Cool-down", "duration_seconds": 300, "target_zone": "Z1", "repeat": 1}
          ],
          "fueling": {"carbs_g_per_h": 60.0, "fluid_ml_per_h": 500.0, "sodium_mg_per_h": 700.0,
                      "carb_source": "glucose:fructose 1:0.8"},
          "template_slug": "vo2max_short", "template_source": "catalogue",
          "evidence": {"kind": "transposed", "label": "Transposed from another sport",
                       "basis": "Rønnestad 2015 [RCT]"},
          "counts_as": "Counts as a threshold session", "counts_as_purpose": "threshold",
          "template_preset": "4x8",
          "template_params": {"sets": 1, "reps": 4, "work_seconds": 480, "rest_seconds": 240},
          "family_sport": "run", "position": 0, "coach_call": true
        }
        """

    @Test("decodes the captured week: three run sessions and only those")
    func decodesWeek() throws {
        let week = try week()
        #expect(week.weekStart.civil?.description == "2026-11-23")
        #expect(week.focus == "Aerobic base")
        #expect(week.phaseIndex == nil)
        #expect(week.current)
        #expect(week.days.map(\.date.text) == ["2026-11-24", "2026-11-26", "2026-11-28"])
        #expect(week.days.map(\.workout) == ["Steady run, 50 min", "Easy run, 40 min", "Long run, 90 min"])
        #expect(week.days.map(\.durationMinutes) == [50, 40, 90])
        #expect(week.days.allSatisfy { $0.sport == "run" && $0.intensity == "Z2" && !$0.isRest })
        #expect(week.days.allSatisfy { $0.presetSport == .run && $0.position == 0 })
    }

    @Test("a captured session with no structure reads every omitted key as empty or false")
    func plainSession() throws {
        let day = try #require(try week().days.first)
        #expect(day.steps.isEmpty)
        #expect(day.fueling == nil)
        #expect(day.fuelingWithheld == nil)
        #expect(day.templateSlug == nil)
        #expect(day.templateSource == nil)
        #expect(day.templatePreset == nil)
        #expect(day.templateParameters == nil)
        #expect(day.evidence == nil)
        #expect(day.outsideEvidence == nil)
        #expect(day.countsAs == nil)
        #expect(day.countsAsPurpose == nil)
        #expect(day.edited == nil)
        #expect(!day.isOutsideEvidence)
        #expect(!day.isAdded)
        #expect(!day.isCoachCall)
        #expect(day.address == SessionAddress(date: PlanDate("2026-11-24"), position: 0))
    }

    @Test("a rest entry carries no duration and no sport for a preset")
    func rest() throws {
        // No capture holds a rest entry: this one is written to the server's `DayCard`.
        let day = try Fixture.decode(
            PlanDay.self,
            from:
                #"{"date": "2026-11-23", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}"#
        )
        #expect(day.isRest)
        #expect(day.sport == "rest")
        #expect(day.intensity.isEmpty)
        #expect(day.durationMinutes == nil)
        #expect(day.presetSport == nil)
        #expect(day.steps.isEmpty)
    }

    @Test("decodes a structured session with every optional key")
    func structured() throws {
        let day = try Fixture.decode(PlanDay.self, from: Self.structuredEntry)
        #expect(day.workout == "4 x 8 min threshold")
        #expect(day.durationMinutes == 68)
        #expect(day.templateSlug == "vo2max_short")
        #expect(day.templateSource == .catalogue)
        #expect(day.templatePreset == "4x8")
        #expect(day.presetSport == .run)
        #expect(day.countsAs == "Counts as a threshold session")
        #expect(day.countsAsPurpose == WorkoutPurpose(rawValue: "threshold"))
        #expect(day.isCoachCall)
        #expect(!day.isOutsideEvidence)

        #expect(day.steps.map(\.label) == ["Warm-up", "Interval", "Recovery", "Cool-down"])
        #expect(day.steps.map(\.durationSeconds) == [900, 480, 240, 300])
        #expect(day.steps.map(\.repeatCount) == [1, 4, 4, 1])
        #expect(day.steps.map(\.repeatGroup) == [nil, 1, 1, nil])
        #expect(day.steps.map(\.targetZone) == ["Z2", "Threshold", "Z1", "Z1"])
        #expect(day.steps[1].note == "Cadence 90+ on the last one")
        #expect(day.steps[0].note == nil)
        #expect(day.steps[0].distanceMeters == nil)

        let fueling = try #require(day.fueling)
        #expect(fueling.carbsGramsPerHour == 60)
        #expect(fueling.fluidMillilitresPerHour == 500)
        #expect(fueling.sodiumMilligramsPerHour == 700)
        #expect(fueling.carbSource == "glucose:fructose 1:0.8")

        let evidence = try #require(day.evidence)
        #expect(evidence.kind == .transposed)
        #expect(evidence.basis == "Rønnestad 2015 [RCT]")
        #expect(evidence.note == nil)
        #expect(evidence.noteKind == nil)

        let values = try #require(day.templateParameters)
        #expect(values.sets == 1)
        #expect(values.reps == 4)
        #expect(values.workSeconds == 480)
        #expect(values.restSeconds == 240)
        #expect(values.setRestSeconds == nil)
        #expect(values.durationMinutes == nil)
    }

    @Test("a session outside its family's evidence carries the mark and the server's words")
    func outside() throws {
        // No capture holds an outside-the-evidence session: this one is written to `DayCard`.
        let day = try Fixture.decode(
            PlanDay.self,
            from: """
                {
                  "date": "2026-11-28", "sport": "strength", "workout": "Max strength", "duration_min": 40,
                  "intensity": "heavy", "rest": false, "template_slug": "strength_max", "template_source": "package",
                  "outside_evidence": "Outside the evidence", "outside": true,
                  "evidence": {"kind": "convention", "label": "Training convention",
                               "note": "No trial covers this session; it follows common coaching practice.",
                               "note_kind": "no_basis_convention"},
                  "position": 1
                }
                """)
        #expect(day.isOutsideEvidence)
        #expect(day.outsideEvidence == "Outside the evidence")
        #expect(day.evidence?.kind == .convention)
        #expect(day.evidence?.basis == nil)
        #expect(day.evidence?.noteKind == .noBasisConvention)
        #expect(day.templateSource == .package)
        #expect(day.presetSport == nil)
    }

    @Test("a distance-only step has no duration, and withheld fuelling says who sets it")
    func distanceAndWithheld() throws {
        // No capture holds a step or withheld fuelling: this entry is written to `DayCard`.
        let day = try Fixture.decode(
            PlanDay.self,
            from: """
                {
                  "date": "2026-11-26", "sport": "run", "workout": "Long run", "duration_min": 110, "intensity": "Z2",
                  "rest": false,
                  "steps": [{"label": "Long run", "duration_seconds": 0, "distance_meters": 18000.0,
                             "target_zone": "Z2", "repeat": 1}],
                  "fueling_withheld": {"reason": "medical_flag", "set_by": "clinician",
                                       "note": "A medical/PAR-Q flag is on file for this athlete."},
                  "family_sport": "run", "position": 0
                }
                """)
        let step = try #require(day.steps.first)
        #expect(step.durationSeconds == 0)
        #expect(step.distanceMeters == 18_000)
        #expect(day.fueling == nil)
        #expect(day.fuelingWithheld?.reason == .medicalFlag)
        #expect(day.fuelingWithheld?.setBy == .clinician)
        #expect(day.fuelingWithheld?.note.isEmpty == false)
    }

    @Test("a day without its position reads as the first of its date, as a card saved before the key travelled")
    func missingPosition() throws {
        let captured = try Fixture.capture("planathlete.calendar-this-week")
        let range = try #require(captured.firstRange(of: #/\{\s*"date": "2026-11-28"[^}]*\}/#))
        let entry = String(captured[range])
        #expect(try Fixture.decode(PlanDay.self, from: entry).position == 0)
        let withoutPosition = entry.replacing(#/,\s*"position": 0/#, with: "")
        #expect(!withoutPosition.contains("position"))
        #expect(try Fixture.decode(PlanDay.self, from: withoutPosition).position == 0)
    }
}

@Suite("Calendar decoding")
struct CalendarDecodingTests {
    @Test("decodes the captured span with workouts and no plan")
    func withoutPlan() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        #expect(calendar.today.description == "2026-11-28")
        #expect(calendar.first.description == "2026-11-23")
        #expect(calendar.last.description == "2026-12-06")
        #expect(calendar.historyStart.description == "2026-06-02")
        #expect(calendar.planWeeks == nil)
        #expect(calendar.garminContribution == nil)
        #expect(calendar.activities.map(\.date.description) == ["2026-11-25", "2026-11-26", "2026-11-26"])

        let run = try #require(calendar.activities.first?.activity)
        #expect(run.providerActivityID == "15000665146615680166")
        #expect(run.provider == "strava")
        #expect(run.name == "Interval Session #30")
        #expect(run.sportType == "run")
        #expect(run.durationSeconds == 3880)
        #expect(run.distanceMeters == 21_911.794921875)
        #expect(run.elevationGainMeters == 248.56629943847656)
        #expect(run.hasGPS)
        #expect(run.summaryPolyline?.hasPrefix("w~{tG") == true)
        #expect(run.attribution == nil)
        let whole = try Date("2026-11-25T03:44:21Z", strategy: .iso8601)
        #expect(abs(run.startDate.timeIntervalSince(whole) - 0.278_449) < 0.001)
    }

    @Test("a null value on a workout is absent")
    func nulls() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        let workout = try #require(calendar.activities.dropFirst().first?.activity)
        #expect(workout.sportType == "workout")
        #expect(workout.distanceMeters == nil)
        #expect(workout.elevationGainMeters == nil)
        #expect(workout.summaryPolyline == nil)
    }

    @Test("a workout is identified by its provider and its id together")
    func identity() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("calendar"))
        let ids = calendar.activities.map(\.activity.id)
        #expect(ids[0].provider == "strava" && ids[0].id == "15000665146615680166")
        #expect(Set(ids).count == 3)
    }

    @Test("a plan that says nothing about the span is no weeks, not null")
    func planSaysNothing() throws {
        let calendar = try Fixture.decode(CalendarResponse.self, from: try Fixture.capture("athlete.calendar"))
        #expect(calendar.planWeeks == [])
        #expect(calendar.activities.count == 6)
    }

    @Test("the captured week decodes in the calendar, and the week after it holds none")
    func planWeeks() throws {
        let thisWeek = try Fixture.decode(
            CalendarResponse.self, from: try Fixture.capture("planathlete.calendar-this-week"))
        #expect(thisWeek.first.description == "2026-11-23")
        #expect(thisWeek.last.description == "2026-11-29")
        #expect(thisWeek.historyStart.description == "2026-06-02")
        #expect(thisWeek.activities.isEmpty)
        #expect(thisWeek.garminContribution == nil)
        #expect(thisWeek.planWeeks?.map(\.weekStart.text) == ["2026-11-23"])
        #expect(thisWeek.planWeeks?.first?.days.count == 3)

        let season = try #require(
            try Fixture.decode(TrainingPlanResponse.self, from: try Fixture.capture("planathlete.training-plan")).plan)
        #expect(thisWeek.planWeeks == season.weeks, "both reads send the same week")

        let nextWeek = try Fixture.decode(
            CalendarResponse.self, from: try Fixture.capture("planathlete.calendar-next-week"))
        #expect(nextWeek.planWeeks == [])
    }

    @Test("Garmin's share decodes, and a share this build does not know keeps its spelling")
    func contribution() throws {
        let captured = try Fixture.capture("calendar")
        for (wire, expected) in [
            ("part", GarminContribution.part), ("sole", .sole), ("most", GarminContribution(rawValue: "most")),
        ] {
            let body = captured.replacingOccurrences(
                of: #""garmin_contribution": null"#, with: #""garmin_contribution": "\#(wire)""#)
            #expect(try Fixture.decode(CalendarResponse.self, from: body).garminContribution == expected)
        }
    }

    @Test("a today that is not a calendar day does not decode")
    func badToday() throws {
        let body = try Fixture.replacingToday(in: try Fixture.capture("calendar"), with: "today")
        #expect(throws: DecodingError.self) {
            try Fixture.decode(CalendarResponse.self, from: body)
        }
    }
}
