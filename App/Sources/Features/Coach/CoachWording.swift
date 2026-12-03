// ABOUTME: The coach shell's words: the day and athletes under the title, the "before 15 h" heading, each decision's note.
// ABOUTME: Pure functions over the server's digest and the catalogue's keys, so the views only lay them out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrPlan
import DravrStrings
import Foundation

/// How the coach's screens word the digest.
enum CoachWording {
    /// « jeudi 26 novembre · 12 athlètes »: the coach's day, and how many athletes share with them.
    static func subtitle(day: Date, sharing: Int) -> String {
        [
            day.formatted(.dateTime.weekday(.wide).day().month(.wide)),
            String(localized: L10n.Companion.Coach.Today.athletes(count: sharing)),
        ]
        .joined(separator: ComponentMetrics.inlineSeparator)
    }

    /// « Douleur forte · plan en pause · 07:52 »: what an alerted athlete reported, in the coach's
    /// words, then when the coach was told.
    static func alerted(_ athlete: AlertedAthlete) -> String {
        [athlete.report, time(athlete.alertedAt)].joined(separator: ComponentMetrics.inlineSeparator)
    }

    /// « Ton avis avant 15 h · 2 », or « Ton avis · 2 » when no proposal is for an athlete's today.
    static func decisionsHeading(_ digest: CoachDigest) -> String {
        let count = digest.decisions.count
        guard let deadline = digest.earliestDecideBy else {
            return String(localized: L10n.Companion.Coach.Today.decisions(count: count))
        }
        return String(localized: L10n.Companion.Coach.Today.decisionsBy(time: time(deadline), count: count))
    }

    /// « Sans réponse de ta part à 15 h, ton plan reste. », when a proposal waits on the hour.
    static func defaultNote(_ digest: CoachDigest) -> String? {
        digest.earliestDecideBy.map { String(localized: L10n.Companion.Coach.Today.defaultNote(time: time($0))) }
    }

    /// One proposed date: « Proposé : 3 × 8 au lieu de 4 × 8 » for the athlete's today, the date
    /// first for any other.
    static func proposal(_ date: ProposedDate) -> String {
        if date.isToday {
            return String(
                localized: L10n.Companion.Coach.Today.proposal(proposed: date.proposed, planned: date.planned))
        }
        return String(
            localized: L10n.Companion.Coach.Today.proposalOn(
                date: civilDay(date.date), proposed: date.proposed, planned: date.planned))
    }

    /// « 9 sur 12 ont répondu · 7 « Le plan me va » ».
    static func tally(_ tally: CheckInTally) -> String {
        [
            String(
                localized: L10n.Companion.Coach.Today.answered(
                    answered: tally.answered.formatted(), sharing: tally.sharing.formatted())),
            String(localized: L10n.Companion.Coach.Today.planOk(count: tally.planOK)),
        ]
        .joined(separator: ComponentMetrics.inlineSeparator)
    }

    /// « Pas encore : Jade, Noah et Sami », or « Tout le monde a répondu. ».
    static func waiting(_ tally: CheckInTally) -> String {
        guard !tally.waiting.isEmpty else {
            return String(localized: L10n.Companion.Coach.Today.allAnswered)
        }
        let names = tally.waiting.map(\.name).formatted(.list(type: .and))
        return String(localized: L10n.Companion.Coach.Today.waiting(names: names))
    }

    /// What became of a call, and whether it is a failure.
    static func note(_ note: DecisionNote) -> (text: String, isFailure: Bool) {
        switch note {
        case .decided(.validate, let name):
            (String(localized: L10n.Companion.Coach.Today.validated(name: name)), false)
        case .decided(.keep, let name):
            (String(localized: L10n.Companion.Coach.Today.kept(name: name)), false)
        case .conflict(let name):
            (String(localized: L10n.Companion.Coach.Today.conflict(name: name)), true)
        case .notCoached(let name):
            (String(localized: L10n.Companion.Coach.Today.notCoached(name: name)), true)
        case .failed:
            (String(localized: L10n.Companion.Coach.Today.decisionFailed), true)
        }
    }

    /// A time of day in the coach's own clock and format.
    private static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// An athlete's civil date (`YYYY-MM-DD`) as the coach reads a day: « samedi 28 nov. », read
    /// and written as the plan's own dates are (``CivilDate``, ``PlanFormat``), so no zone can move
    /// it a day.
    private static func civilDay(_ text: String) -> String {
        guard let day = CivilDate(text) else {
            // The server writes every date in this one form; a value in any other is shown as sent.
            return text
        }
        return PlanFormat.date(day, .dateTime.weekday(.wide).day().month(.abbreviated), locale: .current)
    }
}
