// ABOUTME: The words of the plan card: season and phases, week headings, the marks a session carries, its fuel.
// ABOUTME: Catalogue words are asserted in English and French; the plan's own words must pass through unchanged.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

private let english = Locale(identifier: "en_US")
private let french = Locale(identifier: "fr_FR")

private func entry(_ fields: String) throws -> PlanDay {
    try Fixture.decode(
        PlanDay.self,
        from:
            #"{"date": "2026-11-28", "sport": "run", "workout": "Threshold", "rest": false, "position": 0, \#(fields)}"#
    )
}

private func weekJSON(_ start: String, current: Bool, days: String = "") -> String {
    #"{"week_start": "\#(start)", "focus": "Base", "current": \#(current), "days": [\#(days)]}"#
}

private func phase(intent: String = "Two hard days", current: Bool = false, _ fields: String = "") throws -> PlanPhase {
    try Fixture.decode(
        PlanPhase.self,
        from: """
            {"kind": "build", "start": "2026-11-23", "weeks": 6, "purpose": "Raise the ceiling", "intent": "\(intent)",
             "current": \(current)\(fields.isEmpty ? "" : ", " + fields)}
            """)
}

private func card(weeks: [String] = [], deferred: Int = 0) throws -> PlanCard {
    let goal = #"{"name": "Parkrun PB", "date": "2027-01-23", "discipline": "run_5k", "priority": "A"}"#
    return try Fixture.decode(
        PlanCard.self,
        from: """
            {"goal_race": \(goal), "season_start": "2026-11-23", "season_end": "2027-01-24", "phases": [],
             "weeks": [\(weeks.joined(separator: ","))], "weeks_deferred": \(deferred)}
            """)
}

@Suite("Plan card words")
struct PlanCardWordsTests {
    @Test("a date keeps its year on the goal race and loses it on a week's Monday")
    func dates() throws {
        let day = PlanDate("2027-01-23")
        #expect(PlanCardWords.date(day, locale: english) == "Jan 23, 2027")
        #expect(PlanCardWords.dayMonth(day, locale: english) == "Jan 23")
        #expect(PlanCardWords.date(day, locale: french) == "23 janv. 2027")
        #expect(PlanCardWords.date(PlanDate("soon"), locale: english) == "soon")
        #expect(PlanCardWords.weekday(day, locale: english) == "Sat")
        #expect(PlanCardWords.dayNumber(day, locale: english) == "23")
        #expect(PlanCardWords.spokenDate(day, locale: english) == "Saturday, January 23")
    }

    @Test("a phase chip says its kind and its length, and VoiceOver says which phase is now")
    func phases() throws {
        let build = try phase(#""end": "2027-01-04""#)
        #expect(PlanCardWords.phaseChip(build, locale: english) == "Build · 6 wk")
        #expect(PlanCardWords.phaseSpoken(build, locale: english) == "Build · 6 wk")
        let now = try phase(current: true)
        #expect(PlanCardWords.phaseSpoken(now, locale: english) == "Build · 6 wk, now")
        #expect(PlanCardWords.phaseSpoken(now, locale: french) == "Développement · 6 sem, en cours")
    }

    @Test("a phase kind the catalogue has no word for shows as the server spells it")
    func unknownPhase() {
        #expect(PlanCardWords.phaseName(PlanPhaseKind(rawValue: "deload"), locale: english) == "deload")
    }

    @Test("the current phase's rhythm is its intent, its weekly hours and its hard sessions")
    func rhythm() throws {
        let full = try phase(#""target_hours": 8.0, "hard_sessions_max": 2"#)
        #expect(PlanCardWords.phaseRhythm(full, locale: english) == "Two hard days · 8 h/wk · 2 hard/wk")
        let bare = try phase(intent: "")
        #expect(PlanCardWords.phaseRhythm(bare, locale: english) == "Raise the ceiling")
        let half = try phase(#""target_hours": 7.5"#)
        #expect(PlanCardWords.phaseRhythm(half, locale: english) == "Two hard days · 7.5 h/wk")
    }

    @Test("a week is named when it is the current one or the next, and dated otherwise")
    func weekHeadings() throws {
        let plan = try card(weeks: [
            weekJSON("2026-11-16", current: false), weekJSON("2026-11-23", current: true),
            weekJSON("2026-11-30", current: false), weekJSON("2026-12-07", current: false),
        ])
        let weeks = plan.weeks
        let headings = weeks.enumerated().map { PlanCardWords.weekHeading($1, index: $0, in: plan, locale: english) }
        #expect(headings == ["Week of Nov 16", "This week", "Next week", "Week of Dec 7"])
        let dates = weeks.enumerated().map { PlanCardWords.weekDate($1, index: $0, in: plan, locale: english) }
        #expect(dates == [nil, "Nov 23", "Nov 30", nil])
        #expect(PlanCardWords.weekHeading(weeks[1], index: 1, in: plan, locale: french) == "Cette semaine")
    }

    @Test("the weeks the plan holds beyond the card are counted, and none is no line")
    func moreWeeks() throws {
        #expect(
            PlanCardWords.moreWeeks(try card(weeks: [], deferred: 4), locale: english) == "4 more weeks in the plan")
        #expect(PlanCardWords.moreWeeks(try card(weeks: [], deferred: 1), locale: english) == "1 more week in the plan")
        #expect(PlanCardWords.moreWeeks(try card(weeks: [], deferred: 0), locale: english) == nil)
    }

    @Test("the season's two ends, when the outline gives both")
    func season() throws {
        let plan = try card(weeks: [])
        #expect(PlanCardWords.seasonRange(plan, locale: english) == "Nov 23, 2026 → Jan 24, 2027")
    }

    @Test("a week's entries group by date, in the plan's order, and a date with two sessions is one group")
    func grouping() throws {
        let days = [
            #"{"date": "2026-12-01", "sport": "run", "workout": "A", "intensity": "", "rest": false, "position": 0}"#,
            #"{"date": "2026-12-03", "sport": "run", "workout": "B", "intensity": "", "rest": false, "position": 0}"#,
            #"{"date": "2026-12-03", "sport": "mobility", "workout": "C", "intensity": "", "rest": false, "position": 1}"#,
        ]
        let plan = try card(weeks: [weekJSON("2026-11-30", current: false, days: days.joined(separator: ","))])
        let groups = PlanCardWords.entries(of: try #require(plan.weeks.first))
        #expect(groups.map { $0.map(\.workout) } == [["A"], ["B", "C"]])
    }

    @Test(
        "a session outside the evidence is warned in the reader's words, or the saving turn's when the flag is absent")
    func outside() throws {
        let flagged = try entry(#""intensity": "hard", "outside": true, "outside_evidence": "Außerhalb der Evidenz""#)
        #expect(PlanCardWords.outsideLabel(flagged, locale: english) == "Outside the evidence")
        let legacy = try entry(#""intensity": "hard", "outside_evidence": "Außerhalb der Evidenz""#)
        #expect(PlanCardWords.outsideLabel(legacy, locale: english) == "Außerhalb der Evidenz")
        #expect(PlanCardWords.outsideLabel(try entry(#""intensity": "easy""#), locale: english) == nil)
    }

    @Test("an evidence chip is worded from its kind, and from the server's label for a kind this build lacks")
    func evidence() throws {
        let known = try entry(#""intensity": "z", "evidence": {"kind": "convention", "label": "Convention"}"#)
        let chip = try #require(known.evidence)
        #expect(PlanCardWords.evidenceLabel(chip, locale: english) == "Coaching convention")
        #expect(PlanCardWords.evidenceLabel(chip, locale: french) == "Convention d'entraînement")
        let unknown = try entry(#""intensity": "z", "evidence": {"kind": "anecdote", "label": "Anecdotal"}"#)
        #expect(PlanCardWords.evidenceLabel(try #require(unknown.evidence), locale: english) == "Anecdotal")
    }

    @Test("the evidence sheet cites the studies, else says why there are none")
    func basis() throws {
        let cited = try entry(
            #""intensity": "z", "evidence": {"kind": "transposed", "label": "T", "basis": "Seiler 2010"}"#)
        #expect(PlanCardWords.evidenceBasis(try #require(cited.evidence), locale: english) == "Seiler 2010")
        let reason = try entry(
            #""intensity": "z", "evidence": {"kind": "convention", "label": "C", "note": "x", "note_kind": "no_basis_convention"}"#
        )
        #expect(
            PlanCardWords.evidenceBasis(try #require(reason.evidence), locale: english)
                == "No trial covers this session; it follows coaching practice.")
        let own = try entry(#""intensity": "z", "evidence": {"kind": "convention", "label": "C", "note": "Own words"}"#)
        #expect(PlanCardWords.evidenceBasis(try #require(own.evidence), locale: english) == "Own words")
        let none = try entry(#""intensity": "z", "evidence": {"kind": "convention", "label": "C"}"#)
        #expect(PlanCardWords.evidenceBasis(try #require(none.evidence), locale: english) == nil)
    }

    @Test("the marks of a session come in the order outside, evidence, coach's call")
    func marks() throws {
        let day = try entry(
            #""intensity": "z", "outside": true, "coach_call": true, "evidence": {"kind": "convention", "label": "C"}"#)
        let marks = PlanCardWords.marks(day, locale: english)
        #expect(marks.map(\.text) == ["Outside the evidence", "Coaching convention", "Coach's call"])
        #expect(PlanCardWords.marks(try entry(#""intensity": "z""#), locale: english).isEmpty)
    }

    @Test("an edit that relabelled a session says what it counts as, in the catalogue's word for the purpose")
    func countsAs() throws {
        let known = try entry(
            #""intensity": "z", "counts_as": "Counts as threshold", "counts_as_purpose": "threshold""#)
        #expect(PlanCardWords.countsAs(known, locale: english) == "Counts as threshold work")
        let unknown = try entry(#""intensity": "z", "counts_as": "Counts as x", "counts_as_purpose": "x""#)
        #expect(PlanCardWords.countsAs(unknown, locale: english) == "Counts as x")
        let text = try entry(#""intensity": "z", "counts_as": "Counts as threshold""#)
        #expect(PlanCardWords.countsAs(text, locale: english) == "Counts as threshold")
    }

    @Test("a session's fuel is its carbohydrate, fluid and, when stated, sodium and source")
    func fuel() throws {
        let day = try entry(
            #""intensity": "z", "fueling": {"carbs_g_per_h": 60.0, "fluid_ml_per_h": 500.0, "sodium_mg_per_h": 400.0, "carb_source": "glucose:fructose 1:0.8"}"#
        )
        let line = PlanCardWords.fuelLine(try #require(day.fueling), locale: english)
        #expect(line == "60 g/h carbs · 500 ml/h fluid · ~400 mg/h sodium lost · glucose:fructose 1:0.8")
        #expect(PlanCardWords.fuelLabel(locale: english) == "Fuel")
        #expect(PlanCardWords.fuelWithheld(locale: english).hasPrefix("amounts withheld"))
    }

    @Test("an entry reads aloud as its date, its session, its length and intensity, then its marks")
    func spoken() throws {
        let day = try entry(#""duration_min": 65, "intensity": "threshold", "outside": true"#)
        #expect(
            PlanCardWords.spoken(day, showsDate: true, locale: english)
                == "Saturday, November 28, Threshold · 1h 5m, threshold, Outside the evidence")
        #expect(
            PlanCardWords.spoken(day, showsDate: false, locale: english)
                == "Threshold · 1h 5m, threshold, Outside the evidence")
        let rest = try Fixture.decode(
            PlanDay.self,
            from:
                #"{"date": "2026-11-28", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true, "position": 0}"#
        )
        #expect(PlanCardWords.spoken(rest, showsDate: false, locale: english) == "Rest")
    }
}
