// ABOUTME: The words of the plan card a reply carries: the season, its phases, the weeks, each session's marks and fuel.
// ABOUTME: Joins the plan's own words with the catalogue's, resolved in the reader's locale; the card adds no figure of its own.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
public import Foundation

/// Words for the plan card.
///
/// The plan's words (a workout, an intent, a flavour, a focus) are the server's and are shown as
/// they arrive. What the card says about them is the catalogue's, in the `locale` given, the one
/// the view draws in: a phase kind, a week's heading, an evidence chip, a fuelling line. A kind or
/// a chip this build holds no words for is shown as the server spells it, never as a catalogue key.
///
/// ```swift
/// PlanCardWords.phaseChip(phase, locale: locale)    // "Build · 6 wk"
/// PlanCardWords.date(plan.goalRace.date, locale: locale)    // "Jan 23, 2027"
/// ```
public enum PlanCardWords {
    /// The card's title.
    public static func title(locale: Locale) -> String {
        PlanWords.resolve(L10n.Chat.trainingPlanTitle, locale: locale)
    }

    /// A date with its year, as the goal race and the season's ends show it; the server's own
    /// text when it does not name a calendar day.
    public static func date(_ date: PlanDate, locale: Locale) -> String {
        guard let civil = date.civil else {
            return date.text
        }
        return PlanFormat.date(civil, .dateTime.day().month(.abbreviated).year(), locale: locale)
    }

    /// A date without its year, as a week's Monday shows it.
    public static func dayMonth(_ date: PlanDate, locale: Locale) -> String {
        guard let civil = date.civil else {
            return date.text
        }
        return PlanFormat.date(civil, .dateTime.day().month(.abbreviated), locale: locale)
    }

    /// The goal race's label.
    public static func goalRaceLabel(locale: Locale) -> String {
        PlanWords.resolve(L10n.Plan.Card.goalRace, locale: locale)
    }

    /// A race on one line: its name, its day and its priority.
    public static func raceLine(_ race: GoalRace, locale: Locale) -> String {
        "\(race.name) · \(date(race.date, locale: locale)) (\(race.priority.rawValue))"
    }

    /// The label over the other races of the calendar.
    public static func alsoRacingLabel(locale: Locale) -> String {
        PlanWords.resolve(L10n.Plan.Card.alsoRacing, locale: locale)
    }

    // MARK: Season

    /// The label over the flavour.
    public static func approachLabel(locale: Locale) -> String {
        PlanWords.resolve(L10n.Plan.Card.approach, locale: locale)
    }

    /// The flavour and who chose it, on one line: "Polarized · chosen by your human coach".
    public static func flavourLine(_ flavour: PlanFlavour, locale: Locale) -> String {
        let chooser =
            L10n.Plan.Card.SelectedBy.named("plan.card.selectedBy.\(flavour.selectedBy.rawValue)")
            .map { PlanWords.resolve($0, locale: locale) } ?? flavour.selectedBy.rawValue
        return PlanWords.joined(flavour.label, chooser, locale: locale)
    }

    /// The label over the season's phases.
    public static func seasonLabel(locale: Locale) -> String {
        PlanWords.resolve(L10n.Plan.Card.season, locale: locale)
    }

    /// The season's two ends: "Nov 23, 2026 → Jan 24, 2027"; `nil` unless the outline states both.
    public static func seasonRange(_ plan: PlanCard, locale: Locale) -> String? {
        guard let start = plan.seasonStart, let end = plan.seasonEnd else {
            return nil
        }
        return "\(date(start, locale: locale)) → \(date(end, locale: locale))"
    }

    /// A phase kind in the reader's words, or the kind as the server spells it.
    public static func phaseName(_ kind: PlanPhaseKind, locale: Locale) -> String {
        L10n.Plan.Card.Phase.named("plan.card.phase.\(kind.rawValue)").map { PlanWords.resolve($0, locale: locale) }
            ?? kind.rawValue
    }

    /// One phase of the timeline: its kind and its length in weeks.
    public static func phaseChip(_ phase: PlanPhase, locale: Locale) -> String {
        "\(phaseName(phase.kind, locale: locale)) · "
            + PlanWords.resolve(L10n.Plan.Card.weeksShort(count: phase.weeks), locale: locale)
    }

    /// The phase chip as VoiceOver reads it, which says when the phase is the one covering today.
    public static func phaseSpoken(_ phase: PlanPhase, locale: Locale) -> String {
        let chip = phaseChip(phase, locale: locale)
        return phase.current ? "\(chip), \(PlanWords.resolve(L10n.Plan.Card.now, locale: locale))" : chip
    }

    /// The word that marks the phase covering today.
    public static func nowLabel(locale: Locale) -> String {
        PlanWords.resolve(L10n.Plan.Card.now, locale: locale)
    }

    /// The current phase's rhythm: its intent (else its purpose), then the weekly hours and the
    /// hard sessions it allows, each when the phase states it; `nil` when it states none of them.
    public static func phaseRhythm(_ phase: PlanPhase, locale: Locale) -> String? {
        var parts = [phase.intent.isEmpty ? phase.purpose : phase.intent]
        if let hours = phase.targetHours {
            let figure = hours.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            parts.append(PlanWords.resolve(L10n.Plan.Card.hoursPerWeek(hours: figure), locale: locale))
        }
        if let hard = phase.hardSessionsMax {
            parts.append(PlanWords.resolve(L10n.Plan.Card.hardPerWeek(count: hard), locale: locale))
        }
        let line = parts.filter { !$0.isEmpty }.joined(separator: separator)
        return line.isEmpty ? nil : line
    }

    // MARK: Weeks

    /// A week's heading: "This week" for the week covering today, "Next week" for the one after
    /// it, "Week of Nov 30" for any other; ``dayMonth(_:locale:)`` of its Monday goes beside the two
    /// named weeks.
    public static func weekHeading(_ week: PlanWeek, index: Int, in plan: PlanCard, locale: Locale) -> String {
        let monday = dayMonth(week.weekStart, locale: locale)
        let current = plan.weeks.firstIndex(where: \.current)
        if week.current {
            return PlanWords.resolve(L10n.Plan.Card.thisWeek, locale: locale)
        }
        if let current, index == current + 1 {
            return PlanWords.resolve(L10n.Plan.Card.nextWeek, locale: locale)
        }
        return PlanWords.resolve(L10n.Plan.Card.weekOf(date: monday), locale: locale)
    }

    /// The Monday a named week's heading carries beside it; `nil` for a week whose heading says it.
    public static func weekDate(_ week: PlanWeek, index: Int, in plan: PlanCard, locale: Locale) -> String? {
        let named = week.current || plan.weeks.firstIndex(where: \.current).map { index == $0 + 1 } == true
        return named ? dayMonth(week.weekStart, locale: locale) : nil
    }

    /// How many future weeks the plan holds beyond the card's; `nil` when it holds none.
    public static func moreWeeks(_ plan: PlanCard, locale: Locale) -> String? {
        plan.weeksDeferred > 0
            ? PlanWords.resolve(L10n.Plan.Card.moreWeeks(count: plan.weeksDeferred), locale: locale) : nil
    }

    /// What VoiceOver adds after ``moreWeeks(_:locale:)`` where the line opens those weeks.
    public static func moreWeeksHint(locale: Locale) -> String {
        PlanWords.resolve(L10n.Companion.Plan.moreWeeksHint, locale: locale)
    }

    /// A week's days grouped by date, in the plan's order: a date with two sessions is one group.
    public static func entries(of week: PlanWeek) -> [[PlanDay]] {
        var groups: [[PlanDay]] = []
        for day in week.days {
            if let last = groups.last?.first, last.date == day.date {
                groups[groups.count - 1].append(day)
            } else {
                groups.append([day])
            }
        }
        return groups
    }

    // MARK: Sessions

    /// The weekday of a date, abbreviated; the server's text when it does not name a day.
    public static func weekday(_ date: PlanDate, locale: Locale) -> String {
        date.civil.map { PlanFormat.date($0, .dateTime.weekday(.abbreviated), locale: locale) } ?? date.text
    }

    /// The day of the month; the server's text when the date does not name a day.
    public static func dayNumber(_ date: PlanDate, locale: Locale) -> String {
        date.civil.map { PlanFormat.date($0, .dateTime.day(), locale: locale) } ?? date.text
    }

    /// A date as VoiceOver reads it, in full.
    public static func spokenDate(_ date: PlanDate, locale: Locale) -> String {
        date.civil.map { PlanFormat.date($0, .dateTime.weekday(.wide).month(.wide).day(), locale: locale) }
            ?? date.text
    }

    /// The title of an entry: its workout, or the catalogue's word for a rest entry.
    public static func title(_ day: PlanDay, locale: Locale) -> String {
        day.isRest ? PlanWords.resolve(L10n.Companion.Today.rest, locale: locale) : day.workout
    }

    /// The marks an entry carries beside its facts, each as a chip.
    public static func marks(_ day: PlanDay, locale: Locale) -> [PlanCardMark] {
        var marks: [PlanCardMark] = []
        if let outside = outsideLabel(day, locale: locale) {
            marks.append(PlanCardMark(text: outside, kind: .warning))
        }
        if let evidence = day.evidence {
            marks.append(PlanCardMark(text: evidenceLabel(evidence, locale: locale), kind: .evidence(evidence)))
        }
        if day.isCoachCall {
            marks.append(
                PlanCardMark(text: PlanWords.resolve(L10n.HumanCoach.CoachCall.badge, locale: locale), kind: .coach))
        }
        return marks
    }

    /// The line under an entry when an edit relabelled the session: "Counts as threshold".
    public static func countsAs(_ day: PlanDay, locale: Locale) -> String? {
        if let purpose = day.countsAsPurpose {
            let word =
                L10n.Companion.Plan.Purpose.named("companion.plan.purpose.\(purpose.rawValue)")
                .map { PlanWords.resolve($0, locale: locale) } ?? purpose.rawValue
            return PlanWords.resolve(L10n.Companion.Plan.Evidence.countsAs(purpose: word), locale: locale)
        }
        return day.countsAs
    }

    /// What an evidence chip says: the catalogue's words for its kind, else the server's own label.
    public static func evidenceLabel(_ evidence: DayEvidence, locale: Locale) -> String {
        let words: LocalizedStringResource? =
            switch evidence.kind {
            case .convention: L10n.Companion.Plan.Evidence.convention
            case .transposed: L10n.Companion.Plan.Evidence.transposed
            case .acuteOnly: L10n.Companion.Plan.Evidence.acuteOnly
            case .uncontrolledOnly: L10n.Companion.Plan.Evidence.uncontrolledOnly
            case .acuteUncontrolled: L10n.Companion.Plan.Evidence.acuteUncontrolled
            default: nil
            }
        return words.map { PlanWords.resolve($0, locale: locale) } ?? evidence.label
    }

    /// What the evidence sheet says under a chip: the studies it rests on, else why it cites none,
    /// in the catalogue's words when it names the reason and the server's own when it does not.
    public static func evidenceBasis(_ evidence: DayEvidence, locale: Locale) -> String? {
        if let basis = evidence.basis, !basis.isEmpty {
            return basis
        }
        let words: LocalizedStringResource? =
            switch evidence.noteKind {
            case .noBasisConvention?: L10n.Companion.Plan.Evidence.noBasisConvention
            case .noBasisTransposed?: L10n.Companion.Plan.Evidence.noBasisTransposed
            default: nil
            }
        return words.map { PlanWords.resolve($0, locale: locale) } ?? evidence.note
    }

    /// The title of the evidence sheet.
    public static func evidenceSheetTitle(locale: Locale) -> String {
        PlanWords.resolve(L10n.Plan.Card.Evidence.sheetTitle, locale: locale)
    }

    /// The warning of a session outside its family's evidence, in the reader's words; for a card
    /// saved before the flag travelled, the warning in the language of the turn that saved it.
    public static func outsideLabel(_ day: PlanDay, locale: Locale) -> String? {
        if day.isOutsideEvidence {
            return PlanWords.resolve(L10n.Companion.Plan.Evidence.outside, locale: locale)
        }
        return day.outsideEvidence
    }

    // MARK: Fuel

    /// What a session's fuelling asks, on one line: carbohydrate, fluid and, when stated, sodium.
    public static func fuelLine(_ fueling: PlanFueling, locale: Locale) -> String {
        var parts = [
            PlanWords.resolve(L10n.Chat.fuelCarbs(value: figure(fueling.carbsGramsPerHour, locale)), locale: locale),
            PlanWords.resolve(
                L10n.Chat.fuelFluid(value: figure(fueling.fluidMillilitresPerHour, locale)), locale: locale),
        ]
        if let sodium = fueling.sodiumMilligramsPerHour {
            parts.append(
                PlanWords.resolve(L10n.Chat.fuelSodiumLoss(value: figure(sodium, locale)), locale: locale))
        }
        if let source = fueling.carbSource, !source.isEmpty {
            parts.append(source)
        }
        return parts.joined(separator: separator)
    }

    /// The label before a fuelling line.
    public static func fuelLabel(locale: Locale) -> String {
        PlanWords.resolve(L10n.Chat.fuelLabel, locale: locale)
    }

    /// The line that stands in for a fuelling protocol whose amounts the platform withheld.
    public static func fuelWithheld(locale: Locale) -> String {
        PlanWords.resolve(L10n.Chat.fuelWithheld, locale: locale)
    }

    // MARK: Spoken

    /// An entry as VoiceOver reads its header: the date, the session with its length and
    /// intensity, then its marks and what it counts as.
    public static func spoken(_ day: PlanDay, showsDate: Bool, locale: Locale) -> String {
        var parts: [String] = []
        if showsDate {
            parts.append(spokenDate(day.date, locale: locale))
        }
        if day.isRest {
            parts.append(title(day, locale: locale))
        } else {
            parts.append(PlanWords.sessionLine(day, locale: locale))
            if !day.intensity.isEmpty {
                parts.append(day.intensity)
            }
        }
        parts.append(contentsOf: marks(day, locale: locale).map(\.text))
        if let counts = countsAs(day, locale: locale) {
            parts.append(counts)
        }
        return parts.joined(separator: ", ")
    }

    private static let separator = " · "

    private static func figure(_ value: Double, _ locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}

/// One chip of an entry of the plan card.
public struct PlanCardMark: Equatable, Sendable {
    /// What the chip says.
    public let text: String
    /// What the chip is.
    public let kind: Kind

    /// What a chip is, which decides its tone and whether it opens the evidence behind it.
    public enum Kind: Equatable, Sendable {
        /// The session sits outside its family's evidence.
        case warning
        /// Where the session's evidence stands; it opens the evidence sheet.
        case evidence(DayEvidence)
        /// The coach kept the session as their own call.
        case coach
    }
}
