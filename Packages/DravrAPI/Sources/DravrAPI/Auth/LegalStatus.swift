// ABOUTME: An account's Terms and Privacy Policy status as the server sends it on the user: what is required, accepted, owed.
// ABOUTME: Mirrors `LegalStatus` and `LegalRequirement` in dravr-platform `crates/pierre-core/src/models/legal_acceptance.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// `user.legal`: whether the account owes an acceptance of the Terms and the Privacy Policy, and
/// whether it is refused until it gives one.
///
/// New versions come with a notice period: while it runs the account owes an acceptance
/// (``outstanding``) but is not refused (``isBlocking`` is `false`), and the app offers the accept
/// screen without closing the product. Once it ends, or for an account that never accepted
/// anything, the server refuses every call with `403 LegalAcceptanceRequired` and the app shows
/// only the accept screen.
public struct LegalStatus: Codable, Equatable, Sendable {
    /// What every account must have accepted.
    public let required: LegalRequirement
    /// What this account accepted last; `nil` when it never accepted.
    public let accepted: AcceptedLegalVersions?
    /// Whether the account owes an acceptance: none recorded, or one of other versions.
    public let outstanding: Bool
    /// Whether the account is refused right now. Servers older than the notice period omit it,
    /// and for them an outstanding acceptance always refuses.
    public let blocking: Bool?
    /// Whether the account is only asked: it existed before the Terms were required, so it owes
    /// an acceptance that never refuses it and has no day to meet. Servers older than that
    /// omit it.
    public let askOnly: Bool?

    /// Creates a status. The client decodes these; tests build them to stand for one.
    public init(
        required: LegalRequirement, accepted: AcceptedLegalVersions?, outstanding: Bool, blocking: Bool?,
        askOnly: Bool?
    ) {
        self.required = required
        self.accepted = accepted
        self.outstanding = outstanding
        self.blocking = blocking
        self.askOnly = askOnly
    }

    /// Whether the account is refused until it accepts: ``blocking`` when the server sent it,
    /// else ``outstanding``.
    public var isBlocking: Bool {
        blocking ?? outstanding
    }

    /// Whether the account owes an acceptance it is not yet refused for: the notice period.
    public var isNoticeDue: Bool {
        outstanding && !isBlocking
    }

    /// Whether the notice asks for a first agreement rather than announcing changed documents:
    /// ``askOnly`` when the server sent it.
    public var isAskOnly: Bool {
        askOnly ?? false
    }

    enum CodingKeys: String, CodingKey {
        case required
        case accepted
        case outstanding
        case blocking
        case askOnly = "ask_only"
    }
}

/// What every account must have accepted, with the links the accept screen shows.
///
/// The links stay strings so a value the app cannot parse never fails the whole user, which
/// would fail the sign-in; ``termsPage`` and ``privacyPage`` read them.
public struct LegalRequirement: Codable, Equatable, Sendable {
    /// The Terms of Service version an acceptance must name.
    public let termsVersion: String
    /// The Privacy Policy version an acceptance must name.
    public let privacyVersion: String
    /// The age a person confirms they have reached.
    public let minAge: Int
    /// The Terms of Service page.
    public let termsURL: String
    /// The Privacy Policy page.
    public let privacyURL: String
    /// The day these versions start refusing an account that has not accepted them, as
    /// `YYYY-MM-DD`. Servers older than the notice period omit it.
    public let effectiveAt: String?

    /// Creates a requirement. The client decodes these; tests build them to stand for one.
    public init(
        termsVersion: String, privacyVersion: String, minAge: Int, termsURL: String, privacyURL: String,
        effectiveAt: String?
    ) {
        self.termsVersion = termsVersion
        self.privacyVersion = privacyVersion
        self.minAge = minAge
        self.termsURL = termsURL
        self.privacyURL = privacyURL
        self.effectiveAt = effectiveAt
    }

    /// The Terms of Service page, when the server sent an absolute URL.
    public var termsPage: URL? {
        Self.page(termsURL)
    }

    /// The Privacy Policy page, when the server sent an absolute URL.
    public var privacyPage: URL? {
        Self.page(privacyURL)
    }

    /// ``effectiveAt`` as the start of that day in UTC, the zone a civil date is formatted in so
    /// the day shown is the day sent wherever the device is; `nil` when absent or not a date.
    public var effectiveDay: Date? {
        guard let effectiveAt else {
            return nil
        }
        // A value that is not a date is no day: the screen omits the line rather than fail the user.
        return try? Date(effectiveAt, strategy: Self.civilDate)
    }

    private static let civilDate = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()

    private static func page(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme != nil, url.host() != nil else {
            return nil
        }
        return url
    }

    enum CodingKeys: String, CodingKey {
        case termsVersion = "terms_version"
        case privacyVersion = "privacy_version"
        case minAge = "min_age"
        case termsURL = "terms_url"
        case privacyURL = "privacy_url"
        case effectiveAt = "effective_at"
    }
}

/// The versions an account accepted last.
public struct AcceptedLegalVersions: Codable, Equatable, Sendable {
    /// The Terms of Service version accepted.
    public let termsVersion: String
    /// The Privacy Policy version accepted.
    public let privacyVersion: String
    /// When it was accepted.
    public let acceptedAt: Date

    /// Creates a record. The client decodes these; tests build them to stand for one.
    public init(termsVersion: String, privacyVersion: String, acceptedAt: Date) {
        self.termsVersion = termsVersion
        self.privacyVersion = privacyVersion
        self.acceptedAt = acceptedAt
    }

    enum CodingKeys: String, CodingKey {
        case termsVersion = "terms_version"
        case privacyVersion = "privacy_version"
        case acceptedAt = "accepted_at"
    }
}

extension ServerError {
    /// `details.action` on a refusal that an acceptance answers: the `403
    /// LegalAcceptanceRequired` of any call, and the `400` of an acceptance that named versions
    /// other than the current ones.
    static let acceptLegalTermsAction = "accept_legal_terms"

    private enum LegalDetailKey {
        static let action = "action"
        static let required = "required"
    }

    /// Whether this refusal asks for the current Terms and Privacy Policy to be accepted.
    public var asksForLegalAcceptance: Bool {
        details?[LegalDetailKey.action]?.stringValue == Self.acceptLegalTermsAction
    }

    /// `details.required`: the versions and links the accept screen must show now, when the
    /// refusal carries them.
    public var legalRequirement: LegalRequirement? {
        // `details` was decoded from JSON, so it encodes back; a failure is no requirement either.
        guard let required = details?[LegalDetailKey.required],
            let data = try? WireCoding.makeEncoder().encode(required)
        else {
            return nil
        }
        // A `required` of another shape is no requirement: the caller reads the session's instead.
        return try? WireCoding.makeDecoder().decode(LegalRequirement.self, from: data)
    }
}
