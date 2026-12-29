// ABOUTME: The words of the coach's home for what the roster names by key: reasons, their evidence, form, and the place in a plan.
// ABOUTME: The server decides and ranks; this maps its keys to the catalogue's sentences and formats the dates and counts they take.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrPlan
import DravrStrings
import Foundation

/// How the coach's home words a roster row.
enum CoachReasonWording {
    private typealias Reason = L10n.CoachHome.Reason
    private typealias Evidence = L10n.CoachHome.Evidence

    private static let reasonNamespace = "coachHome.reason."
    private static let evidenceNamespace = "coachHome.evidence."

    /// The sentence one key names, from the values it takes; `nil` when a value it needs was not sent.
    private typealias Sentence = (AttentionValues) -> LocalizedStringResource?

    /// A reason's one line, or `nil` for a kind this build has no words for.
    static func reason(_ reason: AttentionReason) -> String? {
        reasons[String(reason.key.dropFirst(reasonNamespace.count))]?(reason.params).map { String(localized: $0) }
    }

    /// The first evidence line of a reason this build has words for: what the server read it from. A line
    /// that names a sport is left out, since the app has no names for the server's sports.
    static func evidence(_ reason: AttentionReason) -> String? {
        reason.evidence.lazy.compactMap { line in
            evidences[String(line.key.dropFirst(evidenceNamespace.count))]?(line.params).map { String(localized: $0) }
        }
        .first
    }

    private static let reasons: [String: Sentence] = [
        "consentRevoked": { _ in Reason.consentRevoked },
        "unverifiedFigure": { values in
            let count = count(values)
            return count == 1 ? Reason.unverifiedFigureOne : Reason.unverifiedFigure(count: count)
        },
        "providerReconnect": { Reason.providerReconnect(provider: provider($0)) },
        "nothingReceived": { days($0).map { Reason.nothingReceived(days: $0) } ?? Reason.nothingReceivedInLookback },
        "nothingReceivedInLookback": { _ in Reason.nothingReceivedInLookback },
        "nothingReceivedReconnect": { values in
            let provider = provider(values)
            return days(values).map { Reason.nothingReceivedReconnect(days: $0, provider: provider) }
                ?? Reason.nothingReceivedReconnectNoDays(provider: provider)
        },
        "nothingReceivedStale": {
            days($0).map { Reason.nothingReceivedStale(days: $0) } ?? Reason.nothingReceivedStaleNoDays
        },
        "deepFatigueStreak": { values in
            values.number("mornings").map {
                Reason.deepFatigueStreak(mornings: String(localized: L10n.CoachHome.Unit.morning(count: $0)))
            }
        },
        "planDraftWaiting": { _ in Reason.planDraftWaiting },
        "newMemberNoPlan": { Reason.newMemberNoPlan(date: date($0)) },
        "planEnded": { Reason.planEnded(date: date($0)) },
        "plannedSessionsMissed": { values in
            let count = count(values)
            return count == 1 ? Reason.plannedSessionsMissedOne : Reason.plannedSessionsMissed(count: count)
        },
        "unusualBreak": { days($0).map { Reason.unusualBreak(days: $0) } },
    ]

    private static let evidences: [String: Sentence] = [
        "neverShared": { _ in Evidence.neverShared },
        "notSharing": { _ in Evidence.notSharing },
        "sourceNeedsReconnect": { Evidence.sourceNeedsReconnect(provider: provider($0)) },
        "sourceRefusedSince": { Evidence.sourceRefusedSince(provider: provider($0), date: date($0)) },
        "lastReceived": { Evidence.lastReceived(provider: provider($0), date: date($0)) },
        "noSessionReceived": { _ in Evidence.noSessionReceived },
        "dataStale": { _ in Evidence.dataStale },
        "sourcesConnected": { _ in Evidence.sourcesConnected },
        "historyTooShort": { _ in Evidence.historyTooShort },
        "lastTrainingDay": { Evidence.lastTrainingDay(date: date($0)) },
        "formMorning": { Evidence.formMorning(formPct: figure("form_pct", in: $0), date: date($0)) },
        "breakLongestBefore": { values in
            days(values).map { Evidence.breakLongestBefore(weeks: figure("weeks", in: values), days: $0) }
        },
        "trainingDaysPerWeek": { values in
            let count = count(values)
            return count == 1 ? Evidence.trainingDaysPerWeekOne : Evidence.trainingDaysPerWeek(count: count)
        },
        "wellnessNote": { Evidence.wellnessNote(date: date($0), note: text("note", in: $0)) },
        "figureUnmatched": {
            Evidence.figureUnmatched(group: text("group", in: $0), figure: text("figure", in: $0))
        },
        "figuresUnmatched": { values in
            let (count, group) = (count(values), text("group", in: values))
            return count == 1
                ? Evidence.figuresUnmatchedOne(group: group) : Evidence.figuresUnmatched(count: count, group: group)
        },
        "draftConflicts": { _ in Evidence.draftConflicts },
        "joinedGroup": { Evidence.joinedGroup(group: text("group", in: $0), date: date($0)) },
        "planEnded": { Evidence.planEnded(date: date($0)) },
        "planEndedAfterRace": { Evidence.planEndedAfterRace(date: date($0), race: text("race", in: $0)) },
        "plannedSessionsUnmatched": {
            Evidence.plannedSessionsUnmatched(
                missed: figure("missed", in: $0), planned: figure("planned", in: $0), date: date($0))
        },
    ]

    /// Form in words, or `nil` when it was not read or this build does not name the band.
    static func form(_ training: RosterTraining?) -> String? {
        guard let band = training?.form?.band else {
            return nil
        }
        let words = band.split(separator: "_")
        let name = (words.prefix(1) + words.dropFirst().map { Substring($0.capitalized) }).joined()
        return L10n.Home.Status.Band.named("home.status.band." + name).map { String(localized: $0) }
    }

    /// When the athlete last trained: « today », « yesterday », « 4 d ago », or that nothing was received.
    static func lastActivity(_ training: RosterTraining?) -> String? {
        guard let training else {
            return nil
        }
        return switch training.daysSinceLastActivity {
        case nil: String(localized: L10n.CoachHome.Roster.lastNever)
        case 0: String(localized: L10n.CoachHome.Roster.lastToday)
        case 1: String(localized: L10n.CoachHome.Roster.lastYesterday)
        case let days?: String(localized: L10n.CoachHome.Roster.lastDaysAgo(count: days))
        }
    }

    /// « Base, week 6 of 21 », or `nil` outside a phase of the plan.
    static func place(_ plan: RosterPlan?) -> String? {
        guard let plan, let phase = plan.phase, let week = plan.week else {
            return nil
        }
        return String(
            localized: L10n.Companion.Coach.Today.phaseWeek(
                phase: PlanCardWords.phaseName(PlanPhaseKind(rawValue: phase), locale: .current),
                week: week.formatted(), total: plan.weeksTotal.formatted()))
    }

    /// « Marathon de Montréal, 25 Jun », or `nil` for a plan with no goal race.
    static func race(_ plan: RosterPlan?) -> String? {
        plan?.goalRace.map {
            String(localized: L10n.Companion.Coach.Today.raceOn(race: $0.name, date: day($0.date)))
        }
    }

    /// The source the sentence names, by its brand's own spelling.
    private static func provider(_ values: AttentionValues) -> String {
        let slug = values.text("provider") ?? ""
        let name: LocalizedStringResource? =
            switch slug {
            case "garmin": L10n.Providers.garmin
            case "strava": L10n.Providers.strava
            case "polar": L10n.Providers.polar
            case "trainingpeaks": L10n.Providers.trainingpeaks
            case "coros": L10n.Providers.Import.Sources.coros
            case "whoop": L10n.Providers.Import.Sources.whoop
            default: nil
            }
        return name.map { String(localized: $0) } ?? slug.capitalized
    }

    private static func date(_ values: AttentionValues) -> String {
        day(text("date", in: values))
    }

    private static func text(_ name: String, in values: AttentionValues) -> String {
        values.text(name) ?? ""
    }

    private static func figure(_ name: String, in values: AttentionValues) -> String {
        (values.number(name) ?? 0).formatted()
    }

    private static func count(_ values: AttentionValues) -> Int {
        values.number("count") ?? 0
    }

    /// « 6 days », when the server knows how many.
    private static func days(_ values: AttentionValues) -> String? {
        values.number("days").map { String(localized: L10n.CoachHome.Unit.day(count: $0)) }
    }

    /// The day a civil date or an instant begins with, as the coach reads a day: « 28 déc. ». A value in
    /// any other form is shown as the server sent it.
    private static func day(_ text: String) -> String {
        guard let day = CivilDate(String(text.prefix(civilDateLength))) else {
            return text
        }
        return PlanFormat.date(day, .dateTime.day().month(.abbreviated), locale: .current)
    }

    /// The length of `YYYY-MM-DD`.
    private static let civilDateLength = 10
}
