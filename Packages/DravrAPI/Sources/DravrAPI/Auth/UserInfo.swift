// ABOUTME: The signed-in user exactly as the server serialises it on sign-in, refresh and session restore.
// ABOUTME: Mirrors `UserInfo` in dravr-platform `crates/pierre-auth/src/dto/auth.rs`; every wire key is spelled out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The user object of `/oauth/token` and `GET /api/auth/session`.
///
/// There is no subscription tier and no athlete-or-coach role on this payload: `role` is only
/// `user` or `admin`, and the coach signal is ``managesRoster``. Fields the server omits when it
/// did not resolve them are optional, and absence is never read as `false`.
public struct UserInfo: Codable, Equatable, Sendable {
    /// The user's id (a UUID string).
    public let id: String
    /// The same id again, as the server sends it for older clients.
    public let userID: String
    /// The account's email address.
    public let email: String
    /// The display name, when one is set. Always present on the wire, possibly `null`.
    public let displayName: String?
    /// Whether ``role`` is `admin`.
    public let isAdmin: Bool
    /// The permission role.
    public let role: UserRole
    /// The account's standing.
    public let userStatus: UserStatus
    /// The active tenant of this session, omitted when there is none.
    public let tenantID: String?
    /// Whether the email address is confirmed, omitted when the server did not look.
    public let emailVerified: Bool?
    /// For a pending account whose email belonged to a deleted account: the tombstone to clear.
    public let emailTombstone: EmailTombstone?
    /// What a pending account waits on, omitted for a suspended account.
    public let activation: AccountActivation?
    /// When the account was created.
    public let createdAt: Date
    /// The locale the server resolved for the account (`fr`, `en`, `es`, `de`, `pt`).
    public let locale: String
    /// The reply style the person chose. Not a role.
    public let coachingPersona: CoachingPersona
    /// Whether the account has roster (coach) access.
    public let managesRoster: Bool
    /// Whether the person opted in to usage analytics.
    public let analyticsConsent: Bool
    /// Whether the person has answered the analytics question at all.
    public let analyticsConsentAnswered: Bool
    /// What the account must accept, what it accepted and whether it owes an acceptance. Omitted
    /// by servers that predate it and when the server could not read it; settable so an
    /// acceptance's answer updates the stored user without a second read.
    public internal(set) var legal: LegalStatus?

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case email
        case displayName = "display_name"
        case isAdmin = "is_admin"
        case role
        case userStatus = "user_status"
        case tenantID = "tenant_id"
        case emailVerified = "email_verified"
        case emailTombstone = "email_tombstone"
        case activation
        case createdAt = "created_at"
        case locale
        case coachingPersona = "coaching_persona"
        case managesRoster = "manages_roster"
        case analyticsConsent = "analytics_consent"
        case analyticsConsentAnswered = "analytics_consent_answered"
        case legal
    }
}

/// The live tombstone a deleted account left on a pending account's email.
public struct EmailTombstone: Codable, Equatable, Sendable {
    /// The tombstone `POST /api/user/import-tombstones/clear` clears.
    public let tombstoneID: String
    /// When the deleted account's data was deleted.
    public let deletedAt: Date

    enum CodingKeys: String, CodingKey {
        case tombstoneID = "tombstone_id"
        case deletedAt = "deleted_at"
    }
}

/// The permission role of a user. Open-ended so a role this build does not know still decodes.
public struct UserRole: RawRepresentable, Hashable, Codable, Sendable {
    /// The role as the server spells it.
    public let rawValue: String

    /// Creates a role from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// An ordinary account.
    public static let user = Self(rawValue: "user")
    /// An administrator.
    public static let admin = Self(rawValue: "admin")
}

/// The standing of an account. Open-ended so a status this build does not know still decodes.
public struct UserStatus: RawRepresentable, Hashable, Codable, Sendable {
    /// The status as the server spells it.
    public let rawValue: String

    /// Creates a status from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Waiting for email confirmation or an admin's review. Signed in, but every API call
    /// answers 403 `AccountPending`.
    public static let pending = Self(rawValue: "pending")
    /// In good standing.
    public static let active = Self(rawValue: "active")
    /// Suspended: sign-in and refresh are refused.
    public static let suspended = Self(rawValue: "suspended")
}

/// What an account waits on before it is active.
public struct AccountActivation: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Nothing: the account is active.
    public static let active = Self(rawValue: "active")
    /// The confirmation link mailed to the address activates it.
    public static let confirmEmail = Self(rawValue: "confirm_email")
    /// An admin reviews it.
    public static let review = Self(rawValue: "review")
}

/// The reply style a person chose for the coaching agent.
public struct CoachingPersona: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Light, occasional guidance.
    public static let casual = Self(rawValue: "casual")
    /// Regular, engaged guidance.
    public static let enthusiast = Self(rawValue: "enthusiast")
    /// Dense, data-forward guidance.
    public static let powerAthlete = Self(rawValue: "power_athlete")
    /// Guidance written for someone who coaches others.
    public static let coach = Self(rawValue: "coach")
}
