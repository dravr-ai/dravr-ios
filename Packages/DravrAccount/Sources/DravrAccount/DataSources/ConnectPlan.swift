// ABOUTME: What a provider card offers: the step that connects or reconnects it, and the status it shows.
// ABOUTME: The Swift form of dravr-platform `packages/shared-constants/src/connect-plan.ts`, the web's one decision.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A provider whose own account sign-in the server can read through.
///
/// Each names a card (`sciotte*`) and the target the sign-in routes take.
public enum AccountSignInTarget: String, CaseIterable, Equatable, Sendable {
    /// Strava.
    case strava
    /// Garmin.
    case garmin
    /// TrainingPeaks.
    case trainingpeaks
    /// COROS.
    case coros

    /// The key of the card this sign-in connects.
    public var cardKey: String {
        switch self {
        case .strava: "sciotte"
        case .garmin: "sciotte_garmin"
        case .trainingpeaks: "sciotte_trainingpeaks"
        case .coros: "sciotte_coros"
        }
    }

    /// Whether the provider also has an authorization, so its card can connect either way.
    var hasAuthorization: Bool {
        self == .strava || self == .garmin
    }

    /// The sign-in whose card has `cardKey`.
    public init?(cardKey: String) {
        guard let target = Self.allCases.first(where: { $0.cardKey == cardKey }) else {
            return nil
        }
        self = target
    }
}

/// How the Intervals.icu card connects.
public enum IntervalsConnectPath: Equatable, Sendable {
    /// Its authorization.
    case authorize
    /// The person picks: authorization or API key.
    case choose
    /// The API-key form.
    case key
}

/// The step that connects, or reconnects, a card.
public enum ConnectStep: Equatable, Sendable {
    /// The provider's own authorization, in a web authentication session. `provider` is the
    /// name the authorization route takes (`garmin`, `strava`, `whoop`, `wahoo`,
    /// `intervals_icu`), never a `sciotte*` card key.
    case authorize(provider: String)
    /// The provider's own account sign-in.
    case accountSignIn(AccountSignInTarget)
    /// The Intervals.icu dialog.
    case intervals(IntervalsConnectPath)
    /// Nothing: a card that connects without the person (the demo provider).
    case none
}

/// What a card shows, the first match winning.
public enum CardStatus: Equatable, Sendable {
    /// Connected, but sync waits on a notice the person has not accepted.
    case authorizeOwed
    /// Connected, and its connection is no longer usable.
    case reconnect
    /// Connected; nothing from before the connection is held.
    case historyNeeded
    /// Connected; past workouts are held.
    case historyImported
    /// Connected.
    case connected
    /// Not connected.
    case connect
}

/// A consent a provider offers, unticked, when it connects. The connect goes through with none.
public struct OfferedConsent: RawRepresentable, Hashable, Sendable {
    /// The key sent with the connect.
    public let rawValue: String

    /// Creates a consent from its key.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// AI use of Garmin data.
    public static let garminAI = Self(rawValue: "garmin")
    /// Dravr sending workouts to Garmin.
    public static let garminWorkoutTransfer = Self(rawValue: "garmin_workout_transfer")
}

/// Decides what a card offers. The caller checks ``noticeRequired(for:)`` before following
/// ``step(for:)``: a connect that owes a notice is refused without it.
public enum ConnectPlan {
    private enum CardKey {
        static let intervals = "intervals_icu"
        static let whoop = "whoop"
        static let garmin = "garmin"
    }

    /// `details.reason` of an authorization start refused because the provider's seats are gone.
    private static let noSeatReason = "no_seat"

    /// The cards whose provider has a notice to accept before connecting.
    private static let noticeCards: Set<String> = [
        AccountSignInTarget.trainingpeaks.cardKey, AccountSignInTarget.coros.cardKey, CardKey.whoop,
    ]

    /// The cards whose notice gates sync after connecting, not only the connect.
    private static let syncGatingCards: Set<String> = [CardKey.whoop]

    /// The step that connects or reconnects `card`.
    public static func step(for card: ProviderCard) -> ConnectStep {
        if let target = AccountSignInTarget(cardKey: card.provider) {
            guard target.hasAuthorization else {
                return .accountSignIn(target)
            }
            // A reconnect signs in whichever backend the card is connected through: a dead
            // authorization is renewed only through the sign-in, as a dead session is.
            if card.connected && card.needsReauth {
                return .accountSignIn(target)
            }
            return card.recommendedBackend == .oauth ? .authorize(provider: target.rawValue) : .accountSignIn(target)
        }
        if card.provider == CardKey.intervals {
            return .intervals(intervalsPath(for: card))
        }
        return card.requiresOAuth ? .authorize(provider: card.provider) : .none
    }

    /// What `card` shows.
    public static func status(of card: ProviderCard) -> CardStatus {
        if card.connected && card.consentRequired && syncGatingCards.contains(card.provider) {
            return .authorizeOwed
        }
        if card.connected && card.needsReauth {
            return .reconnect
        }
        switch historyState(of: card) {
        case .needed: return .historyNeeded
        case .imported: return .historyImported
        default: return card.connected ? .connected : .connect
        }
    }

    /// The account sign-in that brings a connected card's history in, while it is still needed.
    public static func historySignIn(for card: ProviderCard) -> AccountSignInTarget? {
        guard historyState(of: card) == .needed, let key = card.history.signInTarget else {
            return nil
        }
        return AccountSignInTarget(cardKey: key)
    }

    /// Whether the person must accept the provider's notice before `card` connects. The connect
    /// then carries `noticeAccepted: true`.
    public static func noticeRequired(for card: ProviderCard) -> Bool {
        card.consentRequired && noticeCards.contains(card.provider)
    }

    /// The consents `card` offers when it connects.
    public static func offeredConsents(for card: ProviderCard) -> [OfferedConsent] {
        let garminCards = [CardKey.garmin, AccountSignInTarget.garmin.cardKey]
        return garminCards.contains(card.provider) ? [.garminAI, .garminWorkoutTransfer] : []
    }

    /// Whether a refused connect start means the card's plan changed under the person (the seat
    /// it was shown went), so the cards are read again and the tap follows the new plan.
    public static func refusalReloadsCards(reason: String?) -> Bool {
        reason == noSeatReason
    }

    private static func historyState(of card: ProviderCard) -> HistoryState {
        card.connected ? card.history.state : .notApplicable
    }

    private static func intervalsPath(for card: ProviderCard) -> IntervalsConnectPath {
        guard card.requiresOAuth && !card.ownAppRequired else {
            return .key
        }
        if card.connected && card.connectionType == .manual {
            return .key
        }
        if card.connected && card.connectionType == .oauth {
            return .authorize
        }
        return .choose
    }
}
