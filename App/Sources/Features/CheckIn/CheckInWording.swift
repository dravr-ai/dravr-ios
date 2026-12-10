// ABOUTME: The words of the check-in: its answers, the form's choices, last night as a fact and who an answer goes to.
// ABOUTME: Every sentence is a generated L10n accessor; this file only picks which one a value stands for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrChat
import DravrDesign
import DravrStrings
import Foundation

/// What the check-in says, by value.
enum CheckInWording {
    /// The canonical answer, word for word as every surface says it.
    static func answer(_ kind: CheckInAnswerKind) -> LocalizedStringResource {
        switch kind {
        case .planOk: L10n.CheckIn.Answer.planOk
        case .fatigue: L10n.CheckIn.Answer.fatigue
        case .painOrIll: L10n.CheckIn.Answer.painOrIll
        case .detailed: L10n.CheckIn.Answer.detailed
        }
    }

    static func legs(_ legs: CheckInLegs) -> LocalizedStringResource {
        switch legs {
        case .fresh: L10n.Companion.CheckIn.Legs.fresh
        case .normal: L10n.Companion.CheckIn.Legs.normal
        case .heavy: L10n.Companion.CheckIn.Legs.heavy
        }
    }

    static func energy(_ energy: CheckInEnergy) -> LocalizedStringResource {
        switch energy {
        case .high: L10n.Companion.CheckIn.Energy.high
        case .normal: L10n.Companion.CheckIn.Energy.normal
        case .low: L10n.Companion.CheckIn.Energy.low
        }
    }

    static func pain(_ pain: CheckInPainLevel) -> LocalizedStringResource {
        switch pain {
        case .none: L10n.Companion.CheckIn.Pain.none
        case .light: L10n.Companion.CheckIn.Pain.light
        case .strong: L10n.Companion.CheckIn.Pain.strong
        }
    }

    static func pause(_ pause: CheckInPause) -> LocalizedStringResource {
        switch pause {
        case .illness: L10n.Companion.CheckIn.Pause.illness
        case .injury: L10n.Companion.CheckIn.Pause.injury
        case .travel: L10n.Companion.CheckIn.Pause.travel
        }
    }

    /// Last night as the sheet states it: the time asleep and where it was read. A Garmin night
    /// carries the attribution Garmin requires wherever it is shown; any other source is named by
    /// its provider card, and by the server's own spelling when no card is known.
    static func night(_ night: MeasuredNight, cards: [ProviderCard]) -> String {
        let asleep = Duration.seconds(night.minutes * secondsPerMinute).formatted(
            .units(allowed: [.hours, .minutes], width: .narrow, zeroValueUnits: .hide))
        let source = sourceName(night, cards: cards)
        return String(localized: L10n.Companion.CheckIn.nightRead(duration: asleep, source: source))
    }

    /// Who reads an answer: the human coach and the agent, or the agent alone.
    static func recipients(coach: String?, agent: String) -> String {
        guard let coach else {
            return agent
        }
        return String(localized: L10n.Companion.CheckIn.names(first: coach, second: agent))
    }

    /// The answer as a bubble shows it before the server has its card, in the card's own words:
    /// the canonical answer, or the form's legs, energy, pain and pause on one line.
    static func bubble(_ answer: CheckInAnswer) -> String {
        guard let detail = answer.detail else {
            return String(localized: self.answer(answer.kind))
        }
        var parts = [
            String(localized: L10n.CheckIn.Legs.label(value0: String(localized: cardLegs(detail.legs)))),
            String(localized: L10n.CheckIn.Energy.label(value0: String(localized: cardEnergy(detail.energy)))),
            String(localized: L10n.CheckIn.Pain.label(value0: String(localized: cardPain(detail.pain)))),
        ]
        if let pause = detail.pause {
            parts.append(String(localized: L10n.CheckIn.Pause.label(value0: String(localized: cardPause(pause)))))
        }
        return parts.joined(separator: ComponentMetrics.inlineSeparator)
    }

    private static func cardLegs(_ legs: CheckInLegs) -> LocalizedStringResource {
        switch legs {
        case .fresh: L10n.CheckIn.Legs.fresh
        case .normal: L10n.CheckIn.Legs.normal
        case .heavy: L10n.CheckIn.Legs.heavy
        }
    }

    private static func cardEnergy(_ energy: CheckInEnergy) -> LocalizedStringResource {
        switch energy {
        case .high: L10n.CheckIn.Energy.high
        case .normal: L10n.CheckIn.Energy.normal
        case .low: L10n.CheckIn.Energy.low
        }
    }

    private static func cardPain(_ pain: CheckInPainLevel) -> LocalizedStringResource {
        switch pain {
        case .none: L10n.CheckIn.Pain.none
        case .light: L10n.CheckIn.Pain.light
        case .strong: L10n.CheckIn.Pain.strong
        }
    }

    private static func cardPause(_ pause: CheckInPause) -> LocalizedStringResource {
        switch pause {
        case .illness: L10n.CheckIn.Pause.illness
        case .injury: L10n.CheckIn.Pause.injury
        case .travel: L10n.CheckIn.Pause.travel
        }
    }

    private static func sourceName(_ night: MeasuredNight, cards: [ProviderCard]) -> String {
        night.attribution ?? ProviderCard.displayName(forProviderKey: night.source, in: cards) ?? night.source
    }

    private static let secondsPerMinute = 60
}

extension CheckInWording {
    /// The title of a notification action: the canonical answer's words.
    static func actionTitle(_ action: CheckInNotification.Action) -> String {
        String(localized: answer(action.kind))
    }

    /// What a check-in answered from a notification tells the athlete afterwards: that it was not
    /// sent before the phone was unlocked, that the push asked about a day that is over, or that
    /// the server refused it, whether the action answered in the background or opened the sheet
    /// (« Douleur ou malade » answers first, and the sheet it opens is today's); nothing otherwise
    /// (the card is in the thread, or the answer waits and goes by itself).
    static func notice(_ result: CheckInActionHandler.Result) -> String? {
        switch result {
        case .storageUnavailable:
            String(localized: L10n.Companion.Notification.CheckIn.notSent)
        case .answered(.expired), .opensSheet(sent: .expired):
            String(localized: L10n.Companion.Notification.CheckIn.dayOver)
        case .answered(.rejected), .opensSheet(sent: .rejected):
            String(localized: L10n.Companion.CheckIn.rejected)
        case .answered, .opensSheet, .ignored:
            nil
        }
    }
}

/// The link that opens the check-in: `dravr://check-in`, which a notification's own tap or a
/// message can carry.
enum CheckInLink {
    /// The scheme the app registers, which the sign-in callback uses too.
    static let scheme = "dravr"
    /// The host that names the check-in.
    static let host = "check-in"

    /// Whether `url` is the check-in's.
    static func matches(_ url: URL) -> Bool {
        url.scheme == scheme && url.host() == host
    }
}
