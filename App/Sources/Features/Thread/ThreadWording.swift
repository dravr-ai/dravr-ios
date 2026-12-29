// ABOUTME: Words what DravrChat's thread rules decide: a step key, a failure cause, a day, a channel, a subtitle.
// ABOUTME: Every sentence comes from the generated catalogue; this only picks the key and fills its slots.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrStrings
import Foundation

/// The catalogue string for each thing the thread's rules decide. The rules themselves live in
/// DravrChat (`TurnTrail`, `ThreadTimeline`, `TurnFailureWording`) and are tested there.
enum ThreadWording {
    /// The prefix of the catalogue keys that name a messaging channel, followed by the channel's
    /// slug as the server spells it on a row (`telegram`).
    private static let channelNamespace = "companion.channels."

    /// The words of a step the server named, or the generic step when this build has no string
    /// for the key.
    static func step(_ key: String) -> LocalizedStringResource {
        L10n.Chat.Turn.Step.named(TurnTrail.stepKey(key)) ?? L10n.Chat.Turn.Step.lookingUp
    }

    /// The sentence a failed turn is worded with.
    static func failure(_ wording: TurnFailureWording) -> LocalizedStringResource {
        switch wording {
        case .offline: L10n.Chat.Turn.Failed.offline
        case .timeout: L10n.Chat.Turn.Failed.timeout
        case .unavailable: L10n.Chat.Turn.Failed.unavailable
        case .interrupted: L10n.Companion.Thread.replyInterrupted
        case .rateLimited: L10n.Companion.Errors.rateLimited
        case .notInApp: L10n.Companion.Errors.notInApp
        case .quota(let cap, let current, let limit): quota(cap, current: current, limit: limit)
        case .notSent: L10n.Companion.Thread.sendFailed
        case .replyFailed: L10n.Companion.Thread.replyFailed
        }
    }

    /// The sentence of a used-up quota, which names the cap and its counts.
    private static func quota(_ cap: QuotaLimit, current: Int, limit: Int) -> LocalizedStringResource {
        switch cap {
        case .dailyMessages: L10n.Errors.dailyMessageLimitReached(current: current, limit: limit)
        case .dailyTokens: L10n.Errors.dailyTokenLimitReached(current: current, limit: limit)
        case .weeklyMessages: L10n.Errors.weeklyMessageLimitReached(current: current, limit: limit)
        case .other: L10n.Errors.usageQuotaReached(current: current, limit: limit)
        }
    }

    /// The label of a day separator.
    static func day(_ day: ThreadDay) -> String {
        switch day {
        case .today: String(localized: L10n.Companion.Thread.dayToday)
        case .yesterday: String(localized: L10n.Companion.Thread.dayYesterday)
        case .date(let date): date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
    }

    /// The name of the messaging channel a row came over, or `nil` for the app and the web, which
    /// need no mention, and for a channel this build has no name for.
    static func channel(_ slug: String?) -> String? {
        guard let slug, !slug.isEmpty else {
            return nil
        }
        return L10n.Companion.Channels.named(channelNamespace + slug.lowercased()).map { String(localized: $0) }
    }

    /// What the header of the reader's own thread does on a tap, and the message that tap sends.
    static var changeAgent: String {
        String(localized: L10n.Chat.changeAgent)
    }

    /// The words of the reader's own message. The one the header sends is a command, which the
    /// server stores as such: it reads as the label the person tapped.
    static func ownWords(_ content: String) -> String {
        content == ThreadLead.changeRequest ? changeAgent : content
    }

    /// The line under a thread's title.
    static func subtitle(_ subtitle: ThreadSubtitle) -> String {
        switch subtitle {
        case .lead(let name): name
        case .coachAndAgent(let coach, let agent):
            String(localized: L10n.HumanCoach.threadHeader(coach: coach, agent: agent))
        case .members(let count): String(localized: L10n.Companion.Thread.headerMembers(count: count))
        case .agent(let name): String(localized: L10n.Companion.Thread.headerAgent(agent: name))
        case .agentRole: String(localized: L10n.Companion.Thread.agentByline)
        }
    }

    /// How long a turn has run.
    static func elapsed(_ elapsed: Elapsed) -> LocalizedStringResource {
        switch elapsed {
        case .seconds(let seconds):
            L10n.Chat.Turn.elapsedSeconds(seconds: seconds.formatted())
        case .minutes(let minutes, let seconds):
            L10n.Chat.Turn.elapsedMinutes(minutes: minutes.formatted(), seconds: seconds.formatted())
        case .hours(let hours, let minutes):
            L10n.Chat.Turn.elapsedHours(hours: hours.formatted(), minutes: minutes.formatted())
        }
    }

    /// The sentence of a platform notice about the turn, or `nil` for a kind this build does not know.
    static func notice(_ notice: ReplyNotice) -> LocalizedStringResource? {
        guard case .quotaWarning(let quota) = notice else {
            return nil
        }
        let current = quota.current.formatted()
        let limit = quota.limit.formatted()
        let time = quota.resetsAt.formatted(date: .omitted, time: .shortened)
        if quota.isBurst {
            return L10n.Usage.Burst.messageQuota(current: current, limit: limit, time: time)
        }
        return L10n.Usage.Used.messageQuota(
            percent: quota.percentUsed.formatted(), current: current, limit: limit, time: time)
    }

    /// What a flagged claim lacks: a broken bound, or evidence.
    static func claimStatus(contradicted: Bool) -> String {
        String(localized: contradicted ? L10n.Chat.verdictStatusContradicted : L10n.Chat.verdictStatusUnsupported)
    }
}
