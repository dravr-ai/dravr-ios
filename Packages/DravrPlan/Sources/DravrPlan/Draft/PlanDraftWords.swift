// ABOUTME: The words of the coach's draft card: each changed date, a refused publish's conflict, and what a decision did.
// ABOUTME: The sessions are the plan's own titles; the sentences around them are the catalogue's, in the reader's locale.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
public import Foundation

/// Words for the coach's draft card.
///
/// A changed date reads as the morning digest reads a proposal, « mercredi 3 déc. : Seuil 3 × 8 au
/// lieu de Seuil 4 × 8 »: the server's session titles joined with « + », and « rien de prévu »
/// for a date that holds none.
///
/// ```swift
/// PlanDraftWords.change(change, locale: locale)    // "Wednesday, Dec 3: Threshold 3 × 8 instead of Easy run"
/// ```
public enum PlanDraftWords {
    /// How many dates the card names before it counts the rest.
    public static let datesNamed = 7

    private static let sessionSeparator = " + "

    /// The codes of the calendar gates a publish's push can be refused by, which the card words.
    private enum PushRefusal {
        static let noCalendar = "no_calendar"
        static let noWriteConsent = "no_calendar_write_consent"
        static let chooseCalendar = "choose_calendar"
        static let coachFollower = "coach_follower"
        static let athleteNoAccess = "athlete_no_access"
    }

    /// « Changements proposés pour Léa ».
    public static func title(name: String, locale: Locale) -> String {
        PlanWords.resolve(L10n.Companion.Coach.Draft.title(name: name), locale: locale)
    }

    /// One changed date: the day, what the draft holds, and what the live plan holds instead.
    public static func change(_ change: DraftChange, locale: Locale) -> String {
        PlanWords.resolve(
            L10n.Companion.Coach.Today.proposalOn(
                date: PlanFormat.date(change.date, .dateTime.weekday(.wide).day().month(.abbreviated), locale: locale),
                proposed: sessions(change.proposed, locale: locale),
                planned: sessions(change.planned, locale: locale)),
            locale: locale)
    }

    /// « 3 autres dates », for the dates past ``datesNamed``; `nil` when every date is named.
    public static func moreDates(_ changes: [DraftChange], locale: Locale) -> String? {
        let more = changes.count - datesNamed
        guard more > 0 else {
            return nil
        }
        return PlanWords.resolve(L10n.Plan.Workspace.History.moreDates(count: more), locale: locale)
    }

    /// « Proposer à Léa », or « Publier quand même » once a publish was refused over the athlete's
    /// own changes.
    public static func publish(name: String, overwrite: Bool, locale: Locale) -> String {
        overwrite
            ? PlanWords.resolve(L10n.HumanCoach.PlanDraft.overwrite, locale: locale)
            : PlanWords.resolve(L10n.Companion.Coach.Draft.publish(name: name), locale: locale)
    }

    /// « Plus tard ».
    public static func later(locale: Locale) -> String {
        PlanWords.resolve(L10n.Companion.Coach.Draft.later, locale: locale)
    }

    /// A refused publish: its heading, then a line for the weeks both sides changed and one for a
    /// re-laid season, as far as the draft's state names them.
    public static func conflict(_ state: DraftState?, name: String, locale: Locale) -> [String] {
        var lines = [PlanWords.resolve(L10n.HumanCoach.PlanDraft.conflictTitle(name: name), locale: locale)]
        if let state, !state.conflicts.isEmpty {
            let weeks = state.conflicts.map {
                PlanFormat.date($0.weekStart, .dateTime.day().month(.abbreviated), locale: locale)
            }
            lines.append(
                PlanWords.resolve(
                    L10n.HumanCoach.PlanDraft.conflictWeeks(weeks: weeks.formatted(.list(type: .and).locale(locale))),
                    locale: locale))
        }
        if state?.seasonRelaid == true {
            lines.append(PlanWords.resolve(L10n.HumanCoach.PlanDraft.conflictSeason(name: name), locale: locale))
        }
        return lines
    }

    /// What a publish did: the athlete was told, then their calendar's line.
    public static func published(_ push: CalendarPush, name: String, locale: Locale) -> [String] {
        [
            PlanWords.resolve(L10n.HumanCoach.PlanDraft.published(name: name), locale: locale),
            PlanWords.resolve(calendar(push, name: name), locale: locale),
        ]
    }

    /// Whether a publish put every day on the athlete's calendar.
    public static func isComplete(_ push: CalendarPush) -> Bool {
        push == .pushed(complete: true)
    }

    /// « Mis de côté · le plan de Léa reste tel quel. »
    public static func setAside(name: String, locale: Locale) -> String {
        PlanWords.resolve(L10n.Companion.Coach.Draft.setAside(name: name), locale: locale)
    }

    /// The athlete stopped sharing: nothing in the draft can be decided.
    public static func consentRevoked(name: String, locale: Locale) -> String {
        PlanWords.resolve(L10n.HumanCoach.PlanDraft.consentRevoked(name: name), locale: locale)
    }

    /// The athlete has not agreed to the Terms: nothing about their training is shown or decided.
    public static func termsPending(locale: Locale) -> String {
        PlanWords.resolve(L10n.CoachHome.Detail.hiddenTermsPending, locale: locale)
    }

    /// The first line of a failed decision; the reason follows it.
    public static func failed(_ failure: PlanDraftModel.Failure, name: String, locale: Locale) -> String {
        switch failure {
        case .publish:
            PlanWords.resolve(L10n.Companion.Coach.Draft.publishFailed(name: name), locale: locale)
        }
    }

    /// The calendar line of a publish, worded by the refusing gate's code: a code this build has no
    /// words for sends the coach to the agent in the thread, which reads the full reason.
    private static func calendar(_ push: CalendarPush, name: String) -> LocalizedStringResource {
        switch push {
        case .pushed(true):
            L10n.HumanCoach.PlanDraft.pushed(name: name)
        case .pushed(false):
            L10n.HumanCoach.PlanDraft.pushedPartly(name: name)
        case .notPushed(PushRefusal.noCalendar):
            L10n.HumanCoach.PlanDraft.pushNoCalendar(name: name)
        case .notPushed(PushRefusal.noWriteConsent):
            L10n.HumanCoach.PlanDraft.pushNoConsent(name: name)
        case .notPushed(PushRefusal.chooseCalendar):
            L10n.HumanCoach.PlanDraft.pushChooseCalendar(name: name)
        case .notPushed(PushRefusal.coachFollower), .notPushed(PushRefusal.athleteNoAccess):
            L10n.HumanCoach.PlanDraft.pushNoAccess(name: name)
        case .notPushed:
            L10n.HumanCoach.PlanDraft.pushNotWritten(name: name)
        }
    }

    private static func sessions(_ titles: [String], locale: Locale) -> String {
        titles.isEmpty
            ? PlanWords.resolve(L10n.HumanCoach.Digest.nothing, locale: locale)
            : titles.joined(separator: sessionSeparator)
    }
}
