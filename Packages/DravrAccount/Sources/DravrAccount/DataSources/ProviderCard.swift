// ABOUTME: One data-source card as `GET /api/providers` serves it: what it is, whether it is connected, how it connects.
// ABOUTME: Mirrors `ProviderStatus` in dravr-platform `crates/pierre-auth/src/dto/auth.rs`; every wire key is spelled out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A provider card.
///
/// The card's key is not always the provider's name: the Strava and Garmin cards are named for
/// their sign-in backends (`sciotte`, `sciotte_garmin`), and so are TrainingPeaks
/// (`sciotte_trainingpeaks`) and COROS (`sciotte_coros`). ``ConnectPlan`` turns a card into the
/// step that connects it. Apple Health is not a card: it is a device source with its own routes.
public struct ProviderCard: Decodable, Equatable, Identifiable, Sendable {
    /// The card's key, which the disconnect and consent routes take.
    public let provider: String
    /// The provider's name as the person knows it.
    public let displayName: String
    /// The line under the name, already in the person's language. Shown as served.
    public let description: String
    /// Whether the provider has an authorization of its own.
    public let requiresOAuth: Bool
    /// Whether any backend that can serve the card holds a connection.
    public let connected: Bool
    /// The backend whose connection serves a connected card.
    public let connectedBackend: String?
    /// How the connection behind a connected card was made.
    public let connectionType: ProviderConnectionType?
    /// Whether a connected card's session is no longer usable and must be reconnected.
    public let needsReauth: Bool
    /// What the provider supplies: `activities`, `sleep`, `recovery`, `health`, `planned_workouts`.
    public let capabilities: [String]
    /// For a card with both an authorization and an account sign-in, which a new connection uses.
    public let recommendedBackend: RecommendedBackend?
    /// The authorization seats left, for a seat-limited provider.
    public let seatsLeft: Int?
    /// The admin's order of the ways a card with an account sign-in connects.
    public let connectOrder: ConnectOrder?
    /// Whether the provider's notice must be accepted before connecting.
    public let consentRequired: Bool
    /// Whether no authorization app can serve this account. For Intervals.icu it only means that
    /// its authorization is not offered and the API-key form is the way in.
    public let ownAppRequired: Bool
    /// The redirect URL a person registers in an authorization app of their own. Never called.
    public let oauthCallbackURL: String?
    /// The consent to AI use of this provider's data, for a provider that asks one.
    public let aiConsent: Bool?
    /// The consent to Dravr sending this provider data, for a provider that asks one.
    public let transferConsent: Bool?
    /// The kind of account the connection signed in with, once the provider reported it.
    public let accountRole: ProviderAccountRole?
    /// The link through which a group's coach reads this provider for the person.
    public let delegation: ProviderDelegation?
    /// Where the card's past workouts stand. The server sends it on every card.
    public let history: ProviderHistory

    /// The card's key.
    public var id: String { provider }

    enum CodingKeys: String, CodingKey {
        case provider
        case displayName = "display_name"
        case description
        case requiresOAuth = "requires_oauth"
        case connected
        case connectedBackend = "connected_backend"
        case connectionType = "connection_type"
        case needsReauth = "needs_reauth"
        case capabilities
        case recommendedBackend = "recommended_backend"
        case seatsLeft = "seats_left"
        case connectOrder = "connect_order"
        case consentRequired = "consent_required"
        case ownAppRequired = "own_app_required"
        case oauthCallbackURL = "oauth_callback_url"
        case aiConsent = "ai_consent"
        case transferConsent = "transfer_consent"
        case accountRole = "account_role"
        case delegation
        case history
    }
}

extension ProviderCard {
    /// The name on the card of the provider whose user-facing key is `key` (`strava`, `garmin`,
    /// `intervals_icu`, …), which is not always the card's key: Strava's card is `sciotte`.
    /// `nil` when no card matches, which a caller answers with the server's own spelling.
    public static func displayName(forProviderKey key: String, in cards: [ProviderCard]) -> String? {
        let signInKey = AccountSignInTarget(rawValue: key)?.cardKey
        return cards.first { $0.provider == signInKey }?.displayName
            ?? cards.first { $0.provider == key }?.displayName
    }
}

/// A coach's link to the person's provider, as the card shows it.
public struct ProviderDelegation: Decodable, Equatable, Sendable {
    /// The link's id.
    public let connectionID: String
    /// The group the coach reads through.
    public let groupID: String
    /// That group's name.
    public let groupName: String
    /// The coach's display name, else their email.
    public let coachDisplayName: String
    /// Whether the link waits for the person's answer or is being read.
    public let status: DelegationStatus
    /// Whether the coach must reconnect their own account. The person has nothing to reconnect.
    public let coachNeedsReauth: Bool
    /// Why a confirmed link reads nothing; `nil` while it reads, and for a proposal.
    public let readRefused: String?

    enum CodingKeys: String, CodingKey {
        case connectionID = "connection_id"
        case groupID = "group_id"
        case groupName = "group_name"
        case coachDisplayName = "coach_display_name"
        case status
        case coachNeedsReauth = "coach_needs_reauth"
        case readRefused = "read_refused"
    }
}

/// Where a card's history stands and how it can be brought in.
public struct ProviderHistory: Decodable, Equatable, Sendable {
    /// Where the history stands.
    public let state: HistoryState
    /// The card key of the account sign-in that copies the history once (`sciotte_garmin`), when
    /// one applies.
    public let signInTarget: String?
    /// The export source the server offers for the provider, when it offers one.
    public let archiveSource: String?

    enum CodingKeys: String, CodingKey {
        case state
        case signInTarget = "sign_in_target"
        case archiveSource = "archive_source"
    }
}

/// How a connection was made. Open-ended so a kind this build does not know still decodes.
public struct ProviderConnectionType: RawRepresentable, Hashable, Codable, Sendable {
    /// The kind as the server spells it.
    public let rawValue: String

    /// Creates a kind from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A provider authorization.
    public static let oauth = Self(rawValue: "oauth")
    /// A demo connection that needs nobody.
    public static let synthetic = Self(rawValue: "synthetic")
    /// A pasted credential: an Intervals.icu API key.
    public static let manual = Self(rawValue: "manual")
    /// Read through a group coach's account.
    public static let delegated = Self(rawValue: "delegated")
}

/// Which backend a new connection of a two-backend card uses.
public struct RecommendedBackend: RawRepresentable, Hashable, Codable, Sendable {
    /// The backend as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The provider's authorization.
    public static let oauth = Self(rawValue: "oauth")
    /// The provider's account sign-in.
    public static let mirror = Self(rawValue: "mirror")
}

/// The admin's order of the ways a card with an account sign-in connects.
public struct ConnectOrder: RawRepresentable, Hashable, Codable, Sendable {
    /// The order as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The browser extension, then the credentials, then the authorization. The extension is
    /// web-only, so on a phone this starts with the sign-in in the app's own web view.
    public static let extensionFirst = Self(rawValue: "extension_first")
    /// The credentials first.
    public static let signInFirst = Self(rawValue: "sign_in_first")
    /// The authorization first while a seat is free.
    public static let oauthFirst = Self(rawValue: "oauth_first")
}

/// The kind of account a provider connection signed in with.
public struct ProviderAccountRole: RawRepresentable, Hashable, Codable, Sendable {
    /// The role as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// An athlete's account.
    public static let athlete = Self(rawValue: "athlete")
    /// A coach's account, which keeps no calendar of its own.
    public static let coach = Self(rawValue: "coach")
}

/// Where a coach's link to the person's provider stands.
///
/// The server's status has a third value, `revoked`, which a card never carries: the providers
/// route shows only a live link the group still backs (`member_delegation`, confirmed first, then
/// the newest proposal), and a revoked link is neither.
public struct DelegationStatus: RawRepresentable, Hashable, Codable, Sendable {
    /// The status as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Waiting for the person's answer.
    public static let proposed = Self(rawValue: "proposed")
    /// Being read.
    public static let confirmed = Self(rawValue: "confirmed")
}

/// Where a card's past workouts stand.
public struct HistoryState: RawRepresentable, Hashable, Codable, Sendable {
    /// The state as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The connection serves, and nothing from before it is held.
    public static let needed = Self(rawValue: "needed")
    /// Past workouts are held.
    public static let imported = Self(rawValue: "imported")
    /// The card's source reads its history itself.
    public static let notApplicable = Self(rawValue: "not_applicable")
}
