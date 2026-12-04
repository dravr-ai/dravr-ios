// ABOUTME: The catalogue sentence for each value the settings screens show: a source's status, a cadence, a refusal.
// ABOUTME: Only words: what each value means is decided in DravrAccount, and every sentence comes from L10n.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import DravrStrings
import Foundation

/// The words of the settings screens.
enum SettingsWording {
    /// What a source row says about its connection, and the tone of its dot.
    static func status(of row: SourceRow) -> (text: LocalizedStringResource, tone: StatusTone)? {
        let provider = row.card.displayName
        switch row.status {
        case .connect:
            return nil
        case .connected:
            return (L10n.Companion.Sources.connected, .success)
        case .reconnect:
            return (L10n.Companion.Sources.needsReconnect, .error)
        case .authorizeOwed:
            return (L10n.Providers.authorizeToKeepSyncing(provider: provider), .warning)
        case .historyNeeded:
            return (L10n.Providers.History.needed(provider: provider), .warning)
        case .historyImported:
            return (L10n.Providers.History.imported(provider: provider), .success)
        }
    }

    /// The coach link a source row names.
    static func delegation(_ line: DelegationLine) -> LocalizedStringResource {
        switch line {
        case .connectedThrough(let coach):
            L10n.Providers.connectedThrough(coach: coach)
        case .pendingLink(let coach, let group):
            L10n.Providers.pendingLink(coach: coach, group: group)
        }
    }

    /// The label of a source row's button.
    static func actionLabel(_ action: SourceAction, row: SourceRow) -> LocalizedStringResource {
        let provider = row.card.displayName
        if case .addHistory = action {
            return L10n.Providers.History.add
        }
        switch row.status {
        case .reconnect:
            return L10n.Companion.Sources.reconnect(provider: provider)
        case .authorizeOwed:
            return L10n.Providers.authorizeAction
        case .connect, .connected, .historyNeeded, .historyImported:
            return L10n.Companion.Sources.connect
        }
    }

    /// The name of a notification category; `nil` for one this build does not list.
    static func name(of category: NotificationCategory) -> LocalizedStringResource? {
        switch category {
        case .training: L10n.NotifPrefs.catTraining
        case .recovery: L10n.NotifPrefs.catRecovery
        case .coach: L10n.NotifPrefs.catCoach
        case .achievement: L10n.NotifPrefs.catAchievement
        case .system: L10n.NotifPrefs.catSystem
        default: nil
        }
    }

    /// The line under a notification category.
    static func blurb(of category: NotificationCategory) -> LocalizedStringResource {
        switch category {
        case .training: L10n.NotifPrefs.blurbTraining
        case .recovery: L10n.NotifPrefs.blurbRecovery
        case .coach: L10n.NotifPrefs.blurbCoach
        case .achievement: L10n.NotifPrefs.blurbAchievement
        case .system: L10n.NotifPrefs.blurbSystem
        default: L10n.NotifPrefs.categoryBlurbFallback
        }
    }

    /// The name of a check-in cadence; `nil` for one this build does not list.
    static func name(of cadence: CheckInCadence) -> LocalizedStringResource? {
        switch cadence {
        case .daily: L10n.Settings.checkInDaily
        case .threePerWeek: L10n.Settings.checkInThreePerWeek
        case .weekly: L10n.Settings.checkInWeekly
        case .off: L10n.Settings.checkInOff
        default: nil
        }
    }

    /// When a running cadence goes out, at the server's hour.
    static func hint(for preference: CheckInPreference) -> LocalizedStringResource? {
        guard let hour = CheckInChoice.hour(of: preference) else {
            return nil
        }
        let time = timeOfDay(hour)
        switch CheckInChoice.selected(preference) {
        case .daily: return L10n.Home.GettingStarted.Rows.CheckIn.hintDaily(time: time)
        case .threePerWeek: return L10n.Home.GettingStarted.Rows.CheckIn.hintThreePerWeek(time: time)
        case .weekly: return L10n.Home.GettingStarted.Rows.CheckIn.hintWeekly(time: time)
        default: return nil
        }
    }

    /// The brief's last run, in a sentence; `nil` for an outcome this build does not know.
    static func lastRun(
        of brief: CoachBrief, now: Date = .now, calendar: Calendar = .current
    ) -> LocalizedStringResource? {
        guard let line = BriefRunLine(brief) else {
            return nil
        }
        guard case .ran(let outcome, let date) = line else {
            return L10n.Routines.Settings.LastRun.never
        }
        let when = self.when(date, now: now, calendar: calendar)
        switch outcome {
        case .posted: return L10n.Routines.Settings.LastRun.posted(when: when)
        case .empty: return L10n.Routines.Settings.LastRun.empty(when: when)
        case .held: return L10n.Routines.Settings.LastRun.held(when: when)
        case .skipped: return L10n.Routines.Settings.LastRun.skipped(when: when)
        case .withheld: return L10n.Companion.Settings.briefWithheld(when: when)
        }
    }

    /// "today at 07:00", "yesterday at 07:00" or "on Nov 24 at 07:00".
    static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        switch RelativeDay(date, now: now, calendar: calendar) {
        case .today:
            return String(localized: L10n.Routines.Settings.When.today(time: time))
        case .yesterday:
            return String(localized: L10n.Routines.Settings.When.yesterday(time: time))
        case .other:
            let day = date.formatted(.dateTime.month(.abbreviated).day())
            return String(localized: L10n.Routines.Settings.When.date(date: day, time: time))
        }
    }

    /// A time of day in the person's own format ("8:00 AM", "08:00").
    static func timeOfDay(_ components: DateComponents, calendar: Calendar = .current) -> String {
        let midnight = calendar.startOfDay(for: .now)
        let date = calendar.date(byAdding: components, to: midnight) ?? midnight
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// A blocker of the account deletion, in a sentence.
    static func blocker(_ blocker: DeletionBlocker) -> LocalizedStringResource {
        let sentence = blockerSentences[DeletionBlockerKind(blocker)] ?? L10n.Companion.Deletion.blockerOther
        return sentence(blocker.detail)
    }

    /// The sentence of each blocker kind, which names what holds the account.
    private static let blockerSentences: [DeletionBlockerKind: (String) -> LocalizedStringResource] = [
        .adminConfigAudit: L10n.AccountDeletion.Blocker.adminConfigAudit,
        .adminConfigOverride: L10n.AccountDeletion.Blocker.adminConfigOverride,
        .approvedUser: L10n.AccountDeletion.Blocker.approvedUser,
        .authoredAgent: L10n.AccountDeletion.Blocker.authoredAgent,
        .billingSubscription: L10n.AccountDeletion.Blocker.billingSubscription,
        .coachesCoachingGroup: L10n.AccountDeletion.Blocker.coachesCoachingGroup,
        .createdGroupInvite: L10n.AccountDeletion.Blocker.createdGroupInvite,
        .llmCredentials: L10n.AccountDeletion.Blocker.llmCredentials,
        .ownsCoachingGroup: L10n.AccountDeletion.Blocker.ownsCoachingGroup,
        .ownsTenant: L10n.AccountDeletion.Blocker.ownsTenant,
        .tenantOAuthCredentials: L10n.AccountDeletion.Blocker.tenantOauthCredentials,
    ]

    /// Why the server refused a delete.
    static func refusal(_ refusal: DeletionRefusal) -> LocalizedStringResource {
        switch refusal {
        case .emailMismatch: L10n.AccountDeletion.emailMismatch
        case .passwordRequired: L10n.AccountDeletion.passwordRequired
        case .passwordIncorrect: L10n.AccountDeletion.passwordIncorrect
        case .blocked: L10n.AccountDeletion.blockedTitle
        case .tooManyAttempts: L10n.AccountDeletion.tooManyAttempts
        }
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

    /// A failed write or read, worded from the failure: a refusal for the account's access, the
    /// network, or the screen's own sentence for anything else.
    static func failure(
        _ error: AccountError, otherwise fallback: LocalizedStringResource
    ) -> LocalizedStringResource {
        switch error.apiError {
        case .transport(.offline):
            return L10n.Errors.offline
        case .transport(.timedOut):
            return L10n.Errors.timeout
        case .transport:
            return L10n.Errors.network
        case .server(let server) where server.refusal == .unavailableOverTransport:
            return L10n.Companion.Errors.notInApp
        case .server(let server) where server.refusal == .permissionDenied:
            return L10n.Errors.forbidden
        case .server(let server) where server.code == .rateLimitExceeded:
            return L10n.Companion.Errors.rateLimited
        default:
            return fallback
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
