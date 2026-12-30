// ABOUTME: The account sign-in a person runs in the app's own web view: where to sign in, and the session handed over.
// ABOUTME: Mirrors `BrowserSignin`, `BrowserCookie` and the sign-in step answer in dravr-platform `pierre-routes-auth`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// How one provider is signed in to from the person's own browser
/// (`GET /api/providers/browser-signin`).
public struct BrowserSignIn: Decodable, Equatable, Sendable {
    /// The provider, as the sign-in routes name it: `garmin`, `strava`, `trainingpeaks`, `coros`.
    public let provider: String
    /// The provider's own sign-in page.
    public let loginURL: String
    /// The URLs that say the person is signed in.
    public let successPatterns: [String]
    /// The domain whose cookies make the session.
    public let cookieDomain: String
    /// The cookie the provider sets only when its "Remember Me" box is ticked, for a provider
    /// whose session ends within hours without it; `nil` for one whose session lasts either way.
    /// The server refuses a session that lacks it, so the page is shown with the ask to tick the box.
    public let rememberCookie: String?

    enum CodingKeys: String, CodingKey {
        case provider
        case loginURL = "login_url"
        case successPatterns = "success_patterns"
        case cookieDomain = "cookie_domain"
        case rememberCookie = "remember_cookie"
    }
}

/// One cookie read from the web view after the person signed in.
///
/// A cookie is a credential: it is sent to the server once and never stored or logged here.
public struct BrowserSignInCookie: Encodable, Equatable, Sendable {
    /// The cookie's name.
    public let name: String
    /// The cookie's value.
    public let value: String
    /// The domain the cookie was set under. The server accepts the provider's domain only.
    public let domain: String
    /// The cookie's path.
    public let path: String
    /// Whether the cookie is sent over HTTPS only.
    public let secure: Bool
    /// Whether the cookie is hidden from scripts.
    public let httpOnly: Bool
    /// When the cookie expires, in seconds since the Unix epoch; `nil` for a session cookie.
    public let expires: Double?

    /// Creates a cookie.
    public init(
        name: String, value: String, domain: String, path: String, secure: Bool, httpOnly: Bool, expires: Double?
    ) {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
        self.secure = secure
        self.httpOnly = httpOnly
        self.expires = expires
    }

    /// Creates a cookie from one the web view's cookie store returned.
    public init(_ cookie: HTTPCookie) {
        self.init(
            name: cookie.name, value: cookie.value, domain: cookie.domain, path: cookie.path,
            secure: cookie.isSecure, httpOnly: cookie.isHTTPOnly,
            expires: cookie.expiresDate?.timeIntervalSince1970)
    }

    enum CodingKeys: String, CodingKey {
        case name
        case value
        case domain
        case path
        case secure
        case httpOnly = "http_only"
        case expires
    }
}

/// One verification method a provider offers at its second factor.
public struct TwoFactorOption: Decodable, Equatable, Sendable {
    /// The id the choice is sent back with.
    public let id: String
    /// The provider's own label for it.
    public let label: String

    /// Creates an option. The server's answer carries these; a preview builds one to draw.
    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

/// What an account sign-in step answered.
///
/// A handed-over browser session answers ``connected`` when a read through it succeeded. The
/// other cases are the answers of the server-run credential sign-in, which shares this shape.
public enum AccountSignInStep: Decodable, Equatable, Sendable {
    /// The session is stored. `provider` is the card it connected (`sciotte_coros`).
    case connected(provider: String, shortCircuit: Bool)
    /// The provider asks which second factor to use.
    case twoFactorChoice(options: [TwoFactorOption])
    /// The provider asks for a code. `codeRejected` when it refused the previous one.
    case codeRequired(codeRejected: Bool)
    /// The provider shows a number to tap on the person's phone.
    case numberMatch(number: String)
    /// The provider refused, in its own English words. The app words its own message.
    case failed(error: String)
    /// The provider stopped at a robot check, which `check` opens.
    case takeoverRequired(provider: String, check: SignInCheck)

    private enum Status {
        static let connected = "connected"
        static let twoFactorChoice = "two_factor_choice"
        static let codeRequired = "otp_required"
        static let numberMatch = "number_match"
        static let failed = "failed"
        static let takeoverRequired = "takeover_required"
    }

    /// The reason a code step carries when the previous code was refused.
    private static let codeRejectedReason = "code_rejected"

    enum CodingKeys: String, CodingKey {
        case status
        case provider
        case shortCircuit = "short_circuit"
        case options
        case reason
        case number
        case error
        case takeoverURL = "takeover_url"
        case takeoverCookie = "takeover_cookie"
    }

    /// Decodes the step its `status` names.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let status = try container.decode(String.self, forKey: .status)
        switch status {
        case Status.connected:
            self = .connected(
                provider: try container.decode(String.self, forKey: .provider),
                shortCircuit: try container.decodeIfPresent(Bool.self, forKey: .shortCircuit) ?? false)
        case Status.twoFactorChoice:
            self = .twoFactorChoice(options: try container.decode([TwoFactorOption].self, forKey: .options))
        case Status.codeRequired:
            let reason = try container.decodeIfPresent(String.self, forKey: .reason)
            self = .codeRequired(codeRejected: reason == Self.codeRejectedReason)
        case Status.numberMatch:
            self = .numberMatch(number: try container.decode(String.self, forKey: .number))
        case Status.failed:
            self = .failed(error: try container.decode(String.self, forKey: .error))
        case Status.takeoverRequired:
            let check = SignInCheck(
                address: try container.decode(String.self, forKey: .takeoverURL),
                setCookie: try container.decode(String.self, forKey: .takeoverCookie))
            guard let check else {
                throw DecodingError.dataCorruptedError(
                    forKey: .takeoverCookie, in: container, debugDescription: "unusable robot check")
            }
            self = .takeoverRequired(
                provider: try container.decode(String.self, forKey: .provider), check: check)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .status, in: container, debugDescription: "unknown sign-in step")
        }
    }
}
