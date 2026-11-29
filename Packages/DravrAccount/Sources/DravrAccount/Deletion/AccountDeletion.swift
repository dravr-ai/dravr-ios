// ABOUTME: Self-serve account deletion: what it asks for and what blocks it, the delete itself, and its refusals.
// ABOUTME: Shapes mirror dravr-platform `crates/pierre-routes-auth/src/account_deletion.rs` and `UserReference`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Something other people rely on that refuses the delete until the person resolves it: a group
/// they own or coach, an invite they created, a tenant others belong to, an agent others use, a
/// subscription still live at the billing provider.
public struct DeletionBlocker: Decodable, Equatable, Sendable {
    /// What kind of row holds the account, as the server names it (`owns_coaching_group`,
    /// `coaches_coaching_group`, `created_group_invite`, `owns_tenant`, `authored_agent`,
    /// `billing_subscription`, …).
    public let kind: String
    /// What that row is named by: a group's name, a provider, an email.
    public let detail: String
}

/// What deleting the signed-in account asks for and does (`GET /api/user/account-deletion`).
public struct AccountDeletionPreview: Decodable, Equatable, Sendable {
    /// The email the confirmation must match.
    public let email: String
    /// Whether the delete asks for the account's password. `false` for an account that signs in
    /// only through Google or Apple.
    public let requiresPassword: Bool
    /// The providers the delete disconnects, by their user-facing keys (`strava`, `garmin`,
    /// `whoop`, …), which are not the card keys; ``providerNames(cards:)`` names them.
    public let providers: [String]
    /// What refuses the delete now; empty when the account can be deleted.
    public let blockers: [DeletionBlocker]

    enum CodingKeys: String, CodingKey {
        case email
        case requiresPassword = "requires_password"
        case providers
        case blockers
    }
}

extension AccountDeletionPreview {
    /// The providers the delete disconnects, each by the name on its card ("Strava" for
    /// `strava`, whose card is `sciotte`). A key no card matches keeps the server's spelling,
    /// because a provider the delete disconnects must never drop out of the warning.
    public func providerNames(cards: [ProviderCard]) -> [String] {
        providers.map { key in
            let cardKey = AccountSignInTarget(rawValue: key)?.cardKey ?? key
            return cards.first { $0.provider == cardKey }?.displayName ?? key
        }
    }
}

/// The hash-chained record the server keeps of a deletion, for the person to quote.
public struct DeletionReceipt: Decodable, Equatable, Sendable {
    /// The receipt's id.
    public let id: String
    /// Its position in the server's deletion ledger.
    public let seq: Int64
    /// Its chained hash.
    public let hash: String
}

/// What the server answers once the account is deleted (`POST /api/user/account-deletion`).
public struct AccountDeletionResult: Decodable, Equatable, Sendable {
    /// The providers whose authorization was withdrawn at the provider.
    public let disconnectedProviders: [String]
    /// The deletion's receipt.
    public let receipt: DeletionReceipt

    enum CodingKeys: String, CodingKey {
        case disconnectedProviders = "disconnected_providers"
        case receipt
    }
}

/// Why the server refused a delete. It touched nothing.
///
/// These arrive in the route's own envelope, `{"error": "<reason>", "message": "…"}`, which
/// DravrAPI reads as an `APIError.oauth` whose code is the reason.
public enum DeletionRefusal: Equatable, Sendable {
    /// The typed email is not the account's (400).
    case emailMismatch
    /// The account has a password and none was sent (403).
    case passwordRequired
    /// The password is wrong (403).
    case passwordIncorrect
    /// Something other people rely on references the account (409); the preview lists it.
    case blocked
    /// The account spent its password attempts; `retryAfter` says how long to wait (429).
    case tooManyAttempts(retryAfter: Duration?)

    private enum Reason {
        static let emailMismatch = "email_mismatch"
        static let passwordRequired = "password_required"
        static let passwordIncorrect = "password_incorrect"
        static let blocked = "blocked"
        static let tooManyAttempts = "too_many_attempts"
    }

    /// The refusal `error` stands for, or `nil` for any other failure.
    public init?(_ error: AccountError) {
        guard case .api(.oauth(let refusal)) = error else {
            return nil
        }
        switch refusal.code.rawValue {
        case Reason.emailMismatch: self = .emailMismatch
        case Reason.passwordRequired: self = .passwordRequired
        case Reason.passwordIncorrect: self = .passwordIncorrect
        case Reason.blocked: self = .blocked
        case Reason.tooManyAttempts: self = .tooManyAttempts(retryAfter: refusal.retryAfter)
        default: return nil
        }
    }
}

/// The body of a delete. The password is a credential: it is encoded once into this request and
/// never stored or logged.
private struct DeleteAccountBody: Encodable {
    let confirmEmail: String
    let password: String?

    enum CodingKeys: String, CodingKey {
        case confirmEmail = "confirm_email"
        case password
    }
}

/// The account-deletion routes. Both answer a pending account `403 AccountPending`, never a 401.
public struct AccountDeletionEndpoints: Sendable {
    private static let path = "/api/user/account-deletion"

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Reads what a delete would ask for and what blocks it.
    ///
    /// - Throws: ``AccountError``.
    public func preview() async throws(AccountError) -> AccountDeletionPreview {
        try await Wire.read(
            AccountDeletionPreview.self, APIRequest(.get, Self.path), admission: .anyStanding, through: session)
    }

    /// Deletes the signed-in account and everything it owns, after withdrawing every provider's
    /// authorization at the provider.
    ///
    /// - Parameters:
    ///   - confirmEmail: the account's email, typed by the person as the confirmation.
    ///   - password: the account's password; `nil` when the preview says none is asked.
    /// - Returns: the providers disconnected and the deletion's receipt.
    /// - Throws: ``AccountError``; ``DeletionRefusal/init(_:)`` reads the refusals that touched
    ///   nothing.
    public func delete(confirmEmail: String, password: String?) async throws(AccountError) -> AccountDeletionResult {
        let body = try Wire.body(DeleteAccountBody(confirmEmail: confirmEmail, password: password))
        return try await Wire.read(
            AccountDeletionResult.self, APIRequest(.post, Self.path, body: body), admission: .anyStanding,
            through: session)
    }
}
