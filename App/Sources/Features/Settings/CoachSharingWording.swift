// ABOUTME: The catalogue sentences of the athlete's coach screen: summary, notices, confirmations, each choice's text.
// ABOUTME: Only words: what the coach gets and which answers ask first are decided in DravrAccount and the screen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrStrings
import Foundation

/// The coach's screen states a choice in one line and keeps its whole text a tap away. The whole
/// text is every sentence the web shows for the same choice, word for word: it is what the person
/// reads before an answer that shares more, and what "What this shares" opens.
extension SettingsWording {
    /// The lines atop the coach's screen, resolved in `locale` so each list reads in the language
    /// of the sentence around it.
    static func summary(_ summary: CoachSharingSummary, coach: String, locale: Locale) -> [CoachSummaryLine] {
        guard summary.isSharing else {
            return [
                CoachSummaryLine(.withheld, resolve(L10n.HumanCoach.WhoSees.notSharing(coach: coach), locale)),
                CoachSummaryLine(.tools, resolve(L10n.HumanCoach.SharingScreen.Summary.toolsOff(coach: coach), locale)),
            ]
        }
        typealias Words = L10n.HumanCoach.SharingScreen.Summary
        // The line of `kind` listing `items` in its sentence; none when there is nothing to list.
        func line(
            _ kind: CoachSummaryLine.Kind, _ items: [CoachSharedItem], _ sentence: (String) -> LocalizedStringResource
        ) -> CoachSummaryLine? {
            guard !items.isEmpty else {
                return nil
            }
            let list = items.map { resolve(item($0), locale) }.formatted(.list(type: .and).locale(locale))
            return CoachSummaryLine(kind, resolve(sentence(list), locale))
        }
        return [
            line(.sees, summary.seen) { Words.sees(coach: coach, items: $0) },
            line(.tools, summary.readByTools) { Words.toolsRead(coach: coach, items: $0) },
            line(.told, summary.told) { Words.told(coach: coach, items: $0) },
            line(.withheld, summary.withheld) { Words.notShared(items: $0) },
        ].compactMap { $0 }
    }

    /// One shared thing, as a summary's list names it.
    static func item(_ item: CoachSharedItem) -> LocalizedStringResource {
        switch item {
        case .training: L10n.HumanCoach.SharingScreen.Item.training
        case .plan: L10n.HumanCoach.SharingScreen.Item.plan
        case .messages: L10n.HumanCoach.SharingScreen.Item.messages
        case .wellness: L10n.HumanCoach.SharingScreen.Item.wellness
        case .healthRecords: L10n.HumanCoach.SharingScreen.Item.healthRecords
        case .groupOverview: L10n.HumanCoach.SharingScreen.Item.groupOverview
        case .missedSessions: L10n.HumanCoach.SharingScreen.Item.missedSessions
        case .unusualBreaks: L10n.HumanCoach.SharingScreen.Item.unusualBreaks
        }
    }

    /// A consent row's name: the notice's title for the two checks, so a check reads the same in
    /// its notice and in its row.
    static func shortLabel(_ kind: CoachConsentKind) -> LocalizedStringResource {
        switch kind {
        case .wellness: L10n.HumanCoach.SharingScreen.Row.wellnessLabel
        case .assistant: L10n.HumanCoach.SharingScreen.Row.assistantLabel
        case .missedSessions: L10n.HumanCoach.MissedSessionNotice.title
        case .routineDetection: L10n.HumanCoach.RoutineDetectionNotice.title
        case .healthRecords: L10n.HumanCoach.SharingScreen.Row.healthRecordsLabel
        }
    }

    /// The line under a consent row's name: what turning it on does, or, for a consent the web
    /// grants, where it is changed.
    static func line(_ kind: CoachConsentKind) -> LocalizedStringResource {
        switch kind {
        case .assistant: L10n.HumanCoach.SharingScreen.Row.assistantLine
        case .missedSessions, .routineDetection: L10n.HumanCoach.SharingScreen.Row.toldLine
        case .wellness, .healthRecords: L10n.HumanCoach.SharingScreen.Row.heldLine
        }
    }

    /// The whole text of a consent: the web's sentence naming what it lets the coach do, then its
    /// description where the web has one.
    static func consentText(_ kind: CoachConsentKind, coach: String) -> CoachChoiceText {
        CoachChoiceText(
            statement: consent(kind, coach: coach), paragraphs: [consentHint(kind, coach: coach)].compactMap { $0 })
    }

    /// The whole text of coach sharing: the web's description of its switch.
    static var sharingText: CoachChoiceText {
        CoachChoiceText(statement: nil, paragraphs: [L10n.HumanCoach.shareTrainingHint])
    }

    /// The whole text of a one-time notice: its body as the web shows it.
    static func noticeText(_ notice: CoachNotice, coach: String) -> CoachChoiceText {
        CoachChoiceText(statement: nil, paragraphs: [self.notice(notice, coach: coach).message])
    }

    /// What the consent sheet shows before the answer `place` gives that shares more: the choice's
    /// name, its whole text, and Allow, or for a notice its own answer.
    static func consentWords(_ place: CoachWritePlace, coach: String) -> CoachConsentWords {
        switch place {
        case .sharing:
            CoachConsentWords(
                title: L10n.HumanCoach.shareTraining, text: sharingText, confirm: L10n.HumanCoach.SharingScreen.allow)
        case .consent(let kind):
            CoachConsentWords(
                title: shortLabel(kind), text: consentText(kind, coach: coach),
                confirm: L10n.HumanCoach.SharingScreen.allow)
        case .notice(let notice):
            CoachConsentWords(
                title: self.notice(notice, coach: coach).title, text: noticeText(notice, coach: coach),
                confirm: self.notice(notice, coach: coach).accept)
        }
    }

    /// A one-time notice in one or two short sentences, above its whole text.
    static func statement(_ notice: CoachNotice, coach: String) -> LocalizedStringResource {
        switch notice {
        case .assistant: L10n.HumanCoach.SharingScreen.Notice.assistant(coach: coach)
        case .missedSessions: L10n.HumanCoach.SharingScreen.Notice.missedSessions(coach: coach)
        case .routineDetection: L10n.HumanCoach.SharingScreen.Notice.routineDetection(coach: coach)
        }
    }

    /// A failed write of the coach relationship: what happened and what is left to do when the
    /// server's refusal says, else the words of any settings failure.
    static func coachFailure(_ error: AccountError) -> LocalizedStringResource {
        switch CoachWriteRefusal(error) {
        case .grantNeedsApp: L10n.HumanCoach.SharingScreen.grantNeedsApp
        case nil: failure(error, otherwise: L10n.Groups.consentFailed)
        }
    }

    /// The person's own reading of one coach read: the kind of data it reached.
    static func readClass(_ read: CoachRead) -> LocalizedStringResource? {
        switch CoachReadClass(read) {
        case .training: L10n.HumanCoach.SharingScreen.ReadLog.training
        case .wellness: L10n.HumanCoach.SharingScreen.ReadLog.wellness
        case .other: nil
        }
    }

    /// `resource` in `locale`'s language.
    private static func resolve(_ resource: LocalizedStringResource, _ locale: Locale) -> String {
        var localized = resource
        localized.locale = locale
        return String(localized: localized)
    }

    /// What a consent row lets the coach do.
    static func consent(_ kind: CoachConsentKind, coach: String) -> LocalizedStringResource {
        switch kind {
        case .wellness: L10n.Delegation.wellnessAppsLabel(coach: coach)
        case .assistant: L10n.HumanCoach.AssistantOptIn.label(coach: coach)
        case .missedSessions: L10n.HumanCoach.MissedSessionCheck.label(coach: coach)
        case .routineDetection: L10n.HumanCoach.RoutineDetection.label(coach: coach)
        case .healthRecords: L10n.Delegation.sensitiveT2Label(coach: coach)
        }
    }

    /// The web's description of a consent the coach's screen writes; `nil` for one it only shows.
    static func consentHint(_ kind: CoachConsentKind, coach: String) -> LocalizedStringResource? {
        switch kind {
        case .assistant: L10n.HumanCoach.AssistantOptIn.hint(coach: coach)
        case .missedSessions: L10n.HumanCoach.MissedSessionCheck.hint(coach: coach)
        case .routineDetection: L10n.HumanCoach.RoutineDetection.hint(coach: coach)
        case .wellness, .healthRecords: nil
        }
    }

    /// The line confirming a stored write of the coach relationship: the web's toast, its title
    /// and, for coach sharing, the sentence under it.
    static func confirmation(_ confirmation: CoachWriteConfirmation) -> WriteConfirmationWords {
        switch confirmation {
        case .sharingOn:
            WriteConfirmationWords(title: L10n.Groups.sharingOn, detail: L10n.HumanCoach.sharingOnNotice)
        case .sharingOff:
            WriteConfirmationWords(title: L10n.Groups.sharingOff, detail: L10n.HumanCoach.sharingOffNotice)
        case .consentsSaved:
            WriteConfirmationWords(title: L10n.Delegation.consentsSavedToast, detail: nil)
        }
    }

    /// The words of a one-time coach notice: its title, its sentence naming the coach, and its two
    /// answers, the one that keeps or turns on (`accept`) first, as the web orders them.
    static func notice(_ notice: CoachNotice, coach: String) -> CoachNoticeWords {
        switch notice {
        case .assistant:
            CoachNoticeWords(
                title: L10n.HumanCoach.AssistantNotice.title,
                message: L10n.HumanCoach.AssistantNotice.body(coach: coach),
                accept: L10n.Delegation.wellnessWidenedKeep,
                decline: L10n.Delegation.wellnessRevokeConfirm)
        case .missedSessions:
            CoachNoticeWords(
                title: L10n.HumanCoach.MissedSessionNotice.title,
                message: L10n.HumanCoach.MissedSessionNotice.body(coach: coach),
                accept: L10n.HumanCoach.MissedSessionNotice.keepOn,
                decline: L10n.HumanCoach.MissedSessionNotice.turnOff)
        case .routineDetection:
            CoachNoticeWords(
                title: L10n.HumanCoach.RoutineDetectionNotice.title,
                message: L10n.HumanCoach.RoutineDetectionNotice.body(coach: coach),
                accept: L10n.HumanCoach.RoutineDetectionNotice.turnOn,
                decline: L10n.HumanCoach.RoutineDetectionNotice.notNow)
        }
    }
}

/// The whole text of one choice: the sentence naming what it allows, when it has one apart from
/// its name, then its description.
struct CoachChoiceText {
    /// What the choice lets the coach do, in the web's words.
    let statement: LocalizedStringResource?
    /// The rest, a paragraph each.
    let paragraphs: [LocalizedStringResource]
}

/// One line of the coach screen's summary.
struct CoachSummaryLine: Identifiable {
    /// Who gets what the line lists.
    enum Kind {
        /// The coach sees it, or sees nothing.
        case sees
        /// The coach's AI tools read it, or read nothing.
        case tools
        /// The coach is told of it.
        case told
        /// The coach could see it and does not, or sees nothing while the person does not share.
        case withheld
    }

    let kind: Kind
    /// The sentence, resolved.
    let text: String

    init(_ kind: Kind, _ text: String) {
        self.kind = kind
        self.text = text
    }

    /// A summary holds one line of each kind.
    var id: Kind { kind }

    /// The line's symbol, which only repeats what its sentence says.
    var symbol: String {
        switch kind {
        case .sees: "eye"
        case .tools: "sparkles"
        case .told: "bell"
        case .withheld: "eye.slash"
        }
    }
}

/// The words of a one-time coach notice.
struct CoachNoticeWords {
    /// What the notice is about.
    let title: LocalizedStringResource
    /// The sentence naming the coach.
    let message: LocalizedStringResource
    /// The answer that keeps or turns on.
    let accept: LocalizedStringResource
    /// The other answer: stop, turn off, or not now.
    let decline: LocalizedStringResource
}

/// The words of the line confirming a stored write.
struct WriteConfirmationWords {
    /// What is now true.
    let title: LocalizedStringResource
    /// What it means for the coach, when the web says it.
    let detail: LocalizedStringResource?
}
