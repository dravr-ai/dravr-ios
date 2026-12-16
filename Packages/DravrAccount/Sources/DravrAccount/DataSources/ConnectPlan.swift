// ABOUTME: What a provider card offers: the step that connects or reconnects it, its status, and where a failure goes.
// ABOUTME: The Swift form of connect-plan.ts; refusalReloadsCards is defined only here, pinned only by its Swift tests.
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

    /// What the person signs in to the provider with, as its own sign-in form asks.
    public var identifier: AccountIdentifier {
        switch self {
        case .strava, .coros: .email
        case .garmin: .emailOrUsername
        case .trainingpeaks: .username
        }
    }

    /// The sign-in whose card has `cardKey`.
    public init?(cardKey: String) {
        guard let target = Self.allCases.first(where: { $0.cardKey == cardKey }) else {
            return nil
        }
        self = target
    }
}

/// What a provider's own sign-in form takes to name the account.
public enum AccountIdentifier: Equatable, Sendable {
    /// An email address.
    case email
    /// A username.
    case username
    /// Either.
    case emailOrUsername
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
///
/// An account sign-in runs in one order on every surface: the credentials, then the provider's
/// own page (the app's web view, the phone's counterpart of the web's sign-in extension), then the
/// card's authorization where it has one (``oauthFallbackTarget(for:)``). The rules of
/// `connect-plan.ts` that only steer a desktop browser (`signinExtensionBrowser`, and
/// `refusalReturnsToCard`, which chooses between the card and the web's callback page) have no
/// form here: the phone has no extension store, and an authorization always returns to the app.
public enum ConnectPlan {
    private enum CardKey {
        static let intervals = "intervals_icu"
        static let whoop = "whoop"
        static let garmin = "garmin"
    }

    /// `details.reason` of an authorization start refused because the provider's seats are gone.
    private static let noSeatReason = "no_seat"

    /// `details.reason` of a sign-in that could not complete for a reason that is not the
    /// person's credentials: the sign-in service failed, timed out or shed the login. Mirrors the
    /// server's `SIGN_IN_UNAVAILABLE_REASON`.
    public static let signInUnavailableReason = "sign_in_unavailable"

    /// `details.reason` of a sign-in the provider stopped at a security check (a captcha) the
    /// sign-in service cannot answer. Mirrors the server's `LOGIN_CHALLENGE_REASON`.
    public static let signInChallengeReason = "login_challenge"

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

    /// The card a user-facing provider slug names: `strava`, `garmin`, `trainingpeaks` and `coros`
    /// name the card of their account sign-in (`sciotte`, `sciotte_garmin`…); any other slug is a
    /// card key itself. `cardForSlug` in `connect-plan.ts`.
    public static func card(forSlug slug: String, in cards: [ProviderCard]) -> ProviderCard? {
        let key = AccountSignInTarget(rawValue: slug)?.cardKey ?? slug
        return cards.first { $0.provider == key }
    }

    /// The account sign-in a refused authorization of `provider`, started with `consents`, opens
    /// instead of an error, or `nil`. Only Strava's does, and only when the authorization did not
    /// itself follow that sign-in failing (``ConnectConsents/signInBlocked``), which would loop;
    /// a refused Garmin authorization goes back to its card, which offers it again.
    public static func credentialFallbackOnRefusal(provider: String, after consents: ConnectConsents)
        -> AccountSignInTarget?
    {
        guard !consents.signInBlocked else {
            return nil
        }
        return provider == AccountSignInTarget.strava.rawValue ? .strava : nil
    }

    /// The authorization a failed account sign-in on `card` falls back to, or `nil`: a card whose
    /// sign-in goes first while an authorization seat is free (`recommendedBackend` `mirror` with
    /// seats left), that is not yet connected or asks for a reconnect. With the pool full there is
    /// no authorization to fall back to, and a connected card that needs no reconnect (a history
    /// copy) never falls back. TrainingPeaks and COROS have no authorization at all.
    public static func oauthFallbackTarget(for card: ProviderCard) -> AccountSignInTarget? {
        let settled = card.connected && !card.needsReauth
        guard !settled, card.recommendedBackend == .mirror, let seats = card.seatsLeft, seats > 0,
            let target = AccountSignInTarget(cardKey: card.provider), target.hasAuthorization
        else {
            return nil
        }
        return target
    }

    /// Whether a refused sign-in step moves on to its next step by itself instead of waiting on
    /// the person: the sign-in could not complete, or the provider stopped it at a challenge,
    /// which a retry would meet again. The next step is the provider's own page while it has not
    /// been tried, then the card's authorization (``oauthFallbackTarget(for:)``). Every other
    /// failure shows itself with a retry and, beside it, the same next step for the person to
    /// start, or with the provider's page in the retry's place when only that page helps
    /// (``AccountSignInFailure/offersRetry``): a sign-in never dead-ends.
    public static func signInFallsBackToOAuth(reason: String?) -> Bool {
        reason == signInUnavailableReason || reason == signInChallengeReason
    }

    /// Whether a failed sign-in offers the provider's own page next. The app's web view is always
    /// there, so it is offered once per sign-in: a run of it that failed is not offered again, and
    /// the card's authorization comes next. `signInExtensionStep` in `connect-plan.ts` with the
    /// extension installed and no browser, as the mobile app asks it. The one `cause` that offers
    /// it again is ``AccountSignInFailure/Cause/notRemembered``: the box to tick is on that page.
    public static func offersProviderPage(tried: Bool, after cause: AccountSignInFailure.Cause) -> Bool {
        !tried || cause == .notRemembered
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
