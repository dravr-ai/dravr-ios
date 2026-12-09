// ABOUTME: The typed failure of an API call: transport, the server's two error envelopes, coding.
// ABOUTME: Carries the status, the server's code, the request id and Retry-After, never a URL or a token.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Why an API call failed.
///
/// A 403 never ends the session: read ``refusal`` and show the matching state. Only
/// ``signedOut`` means the person has to sign in again.
public enum APIError: Error, Equatable, Sendable {
    /// No HTTP response arrived. The session is untouched.
    case transport(TransportError)
    /// The server refused with its API error envelope (`code`, `message`, `details`).
    case server(ServerError)
    /// The token endpoint refused with the OAuth envelope (`error`, `error_description`).
    case oauth(OAuthError)
    /// An error status whose body matched neither envelope (a proxy's error page).
    case unexpectedStatus(status: Int, requestID: String?, retryAfter: Duration?)
    /// A success whose body did not decode as `type`.
    case decoding(type: String, requestID: String?)
    /// A request body of `type` that could not be encoded.
    case encoding(type: String)
    /// A request whose path cannot be joined to the base URL.
    case invalidRequest(path: String)
    /// There is no session: none was stored, or the server refused to renew it.
    case signedOut

    /// The HTTP status, when the server answered.
    public var status: Int? {
        switch self {
        case .server(let error): error.status
        case .oauth(let error): error.status
        case .unexpectedStatus(let status, _, _): status
        case .transport, .decoding, .encoding, .invalidRequest, .signedOut: nil
        }
    }

    /// The server's id for the request, to quote in a log line or a support message.
    public var requestID: String? {
        switch self {
        case .server(let error): error.requestID
        case .oauth(let error): error.requestID
        case .unexpectedStatus(_, let requestID, _), .decoding(_, let requestID): requestID
        case .transport, .encoding, .invalidRequest, .signedOut: nil
        }
    }

    /// How long the server asked the client to wait, on a 429 or a 503.
    public var retryAfter: Duration? {
        switch self {
        case .server(let error): error.retryAfter
        case .oauth(let error): error.retryAfter
        case .unexpectedStatus(_, _, let retryAfter): retryAfter
        case .transport, .decoding, .encoding, .invalidRequest, .signedOut: nil
        }
    }

    /// What a 403 means for a person who stays signed in.
    public var refusal: AccessRefusal? {
        guard case .server(let error) = self else {
            return nil
        }
        return error.refusal
    }

    /// Whether the server answered 409: the request met a state that moved under it.
    public var isConflict: Bool {
        status == HTTPStatus.conflict
    }

    /// Whether the server did not accept the credential (a 401), the one status a refresh fixes.
    public var isUnauthorized: Bool {
        status == HTTPStatus.unauthorized
    }

    /// A short description for a log line: the kind of failure, the status, the server's code and
    /// the request id. Never the server's message or details, which can name a person.
    public var logLabel: String {
        let kind =
            switch self {
            case .transport(let error): "transport \(error)"
            case .server(let error): "server \(error.status) \(error.code.rawValue)"
            case .oauth(let error): "oauth \(error.status) \(error.code.rawValue)"
            case .unexpectedStatus(let status, _, _): "status \(status)"
            case .decoding(let type, _): "undecodable \(type)"
            case .encoding(let type): "unencodable \(type)"
            case .invalidRequest(let path): "invalid request \(path)"
            case .signedOut: "signed out"
            }
        return "\(kind) request_id=\(requestID ?? NetworkLog.noRequestID)"
    }
}

/// The statuses the client branches on.
enum HTTPStatus {
    static let success = 200..<300
    static let notModified = 304
    static let badRequest = 400
    static let unauthorized = 401
    static let forbidden = 403
    static let conflict = 409
    static let tooManyRequests = 429
    static let serviceUnavailable = 503
}

/// A refusal in the API's own envelope: `{code, message, details, request_id, timestamp}`.
public struct ServerError: Equatable, Sendable {
    /// The HTTP status.
    public let status: Int
    /// The server's stable error code.
    public let code: ServerErrorCode
    /// The server's English description. Shown only as a last resort: the app words a failure
    /// from ``code`` and ``reason`` in the person's language.
    public let message: String
    /// `details.reason`, the machine-readable cause a route documents.
    public let reason: String?
    /// The whole `details` object, when one was sent.
    public let details: JSONValue?
    /// The server's id for the request.
    public let requestID: String?
    /// When the server produced the error.
    public let timestamp: Date?
    /// How long to wait before trying again, on a 429 or a 503.
    public let retryAfter: Duration?

    /// Creates a refusal. The client builds these from responses; a feature's tests build them
    /// to stand for one.
    public init(
        status: Int,
        code: ServerErrorCode,
        message: String,
        reason: String? = nil,
        details: JSONValue? = nil,
        requestID: String? = nil,
        timestamp: Date? = nil,
        retryAfter: Duration? = nil
    ) {
        self.status = status
        self.code = code
        self.message = message
        self.reason = reason
        self.details = details
        self.requestID = requestID
        self.timestamp = timestamp
        self.retryAfter = retryAfter
    }

    /// What this refusal means for a signed-in person, when it is a 403.
    public var refusal: AccessRefusal? {
        guard status == HTTPStatus.forbidden else {
            return nil
        }
        return AccessRefusal(code)
    }
}

/// A refusal in the OAuth envelope of `/oauth/token`: `{error, error_description, reason}`.
public struct OAuthError: Equatable, Sendable {
    /// The HTTP status.
    public let status: Int
    /// The RFC 6749 error code.
    public let code: OAuthErrorCode
    /// The server's English description.
    public let description: String?
    /// The account state an `access_denied` refused; `nil` on every other error.
    public let reason: OAuthDenialReason?
    /// The server's id for the request.
    public let requestID: String?
    /// How long to wait before trying again, on a 429 or a 503.
    public let retryAfter: Duration?

    /// Creates a refusal. The client builds these from responses; a feature's tests build them
    /// to stand for one.
    public init(
        status: Int,
        code: OAuthErrorCode,
        description: String? = nil,
        reason: OAuthDenialReason? = nil,
        requestID: String? = nil,
        retryAfter: Duration? = nil
    ) {
        self.status = status
        self.code = code
        self.description = description
        self.reason = reason
        self.requestID = requestID
        self.retryAfter = retryAfter
    }
}

/// The `code` of the API error envelope: the server's error variant name.
///
/// Open-ended on purpose: the server's list is `non_exhaustive`, and a code this build has never
/// heard of must still decode.
public struct ServerErrorCode: RawRepresentable, Hashable, Codable, Sendable {
    /// The code as the server spells it.
    public let rawValue: String

    /// Creates a code from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// 401: no credential was sent.
    public static let authRequired = Self(rawValue: "AuthRequired")
    /// 401: the credential is invalid or has lapsed.
    public static let authInvalid = Self(rawValue: "AuthInvalid")
    /// 403: a token named by the request has expired.
    public static let authExpired = Self(rawValue: "AuthExpired")
    /// 403: a token named by the request is malformed.
    public static let authMalformed = Self(rawValue: "AuthMalformed")
    /// 403: a connected provider must be authorized again.
    public static let providerAuthRequired = Self(rawValue: "ProviderAuthRequired")
    /// 403: no provider is connected.
    public static let noProviderConnected = Self(rawValue: "NoProviderConnected")
    /// 403: the account may not do this.
    public static let permissionDenied = Self(rawValue: "PermissionDenied")
    /// 403: the account is waiting for activation.
    public static let accountPending = Self(rawValue: "AccountPending")
    /// 403: the account is suspended.
    public static let accountSuspended = Self(rawValue: "AccountSuspended")
    /// 403: the account must accept the current Terms and Privacy Policy first.
    public static let legalAcceptanceRequired = Self(rawValue: "LegalAcceptanceRequired")
    /// 403: the data is not served to this kind of client.
    public static let unavailableOverTransport = Self(rawValue: "UnavailableOverTransport")
    /// 429: too many requests.
    public static let rateLimitExceeded = Self(rawValue: "RateLimitExceeded")
    /// 429: a usage quota is spent.
    public static let quotaExceeded = Self(rawValue: "QuotaExceeded")
    /// 400: the input is invalid.
    public static let invalidInput = Self(rawValue: "InvalidInput")
    /// 400: a required field is missing.
    public static let missingRequiredField = Self(rawValue: "MissingRequiredField")
    /// 400: the format is invalid.
    public static let invalidFormat = Self(rawValue: "InvalidFormat")
    /// 400: a value is out of range.
    public static let valueOutOfRange = Self(rawValue: "ValueOutOfRange")
    /// 404: no such resource, or none this account may see.
    public static let resourceNotFound = Self(rawValue: "ResourceNotFound")
    /// 409: the resource already exists.
    public static let resourceAlreadyExists = Self(rawValue: "ResourceAlreadyExists")
    /// 409: the resource is locked.
    public static let resourceLocked = Self(rawValue: "ResourceLocked")
    /// 503: the resource is unavailable at the moment.
    public static let resourceUnavailable = Self(rawValue: "ResourceUnavailable")
    /// 502: an external service the server called failed.
    public static let externalServiceError = Self(rawValue: "ExternalServiceError")
    /// 502: an external service the server called is unavailable.
    public static let externalServiceUnavailable = Self(rawValue: "ExternalServiceUnavailable")
    /// 503: an external service the server called throttled it.
    public static let externalRateLimited = Self(rawValue: "ExternalRateLimited")
    /// 500: the server failed.
    public static let internalError = Self(rawValue: "InternalError")
}

/// The `error` of the OAuth envelope.
public struct OAuthErrorCode: RawRepresentable, Hashable, Codable, Sendable {
    /// The code as the server spells it.
    public let rawValue: String

    /// Creates a code from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The request is malformed or misses a field.
    public static let invalidRequest = Self(rawValue: "invalid_request")
    /// The code or the refresh token is unknown, spent, expired, revoked or replayed.
    public static let invalidGrant = Self(rawValue: "invalid_grant")
    /// As a 400: device evidence was refused. As a 401: the client id is not a first-party app.
    public static let invalidClient = Self(rawValue: "invalid_client")
    /// The account is refused; ``OAuthError/reason`` says why.
    public static let accessDenied = Self(rawValue: "access_denied")
    /// The grant type is not served.
    public static let unsupportedGrantType = Self(rawValue: "unsupported_grant_type")
    /// The server failed; the session it was asked about is still good.
    public static let serverError = Self(rawValue: "server_error")
}

/// The `reason` of an `access_denied` token refusal: the account state the server refused.
///
/// Open-ended on purpose: the server may name a state this build has never heard of, and the
/// refusal must still decode.
public struct OAuthDenialReason: RawRepresentable, Hashable, Codable, Sendable {
    /// The reason as the server spells it.
    public let rawValue: String

    /// Creates a reason from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The account is suspended. The refresh token is kept and exchanges again once the
    /// suspension is lifted.
    public static let accountSuspended = Self(rawValue: "account_suspended")
    /// The account waits for an admin's approval.
    public static let accountPending = Self(rawValue: "account_pending")
    /// The account is not permitted this grant: no standing the app can show or wait out.
    public static let permissionDenied = Self(rawValue: "permission_denied")
}

/// What a 403 means. None of these signs the person out.
public enum AccessRefusal: Equatable, Sendable {
    /// The account waits for its email to be confirmed or for an admin's review.
    case accountPending
    /// The account is suspended.
    case accountSuspended
    /// The account must accept the current Terms and Privacy Policy, then everything answers.
    case legalAcceptanceRequired
    /// The account may not do this, and signing in again would not change that.
    case permissionDenied
    /// No provider is connected.
    case noProviderConnected
    /// A connected provider must be authorized again.
    case providerAuthRequired
    /// The data is not served to the mobile app.
    case unavailableOverTransport
    /// A token the request named (not the session) has expired.
    case tokenExpired
    /// A token the request named (not the session) is malformed.
    case tokenMalformed
    /// A 403 with a code this build does not know.
    case other(ServerErrorCode)

    init(_ code: ServerErrorCode) {
        self =
            switch code {
            case .accountPending: .accountPending
            case .accountSuspended: .accountSuspended
            case .legalAcceptanceRequired: .legalAcceptanceRequired
            case .permissionDenied: .permissionDenied
            case .noProviderConnected: .noProviderConnected
            case .providerAuthRequired: .providerAuthRequired
            case .unavailableOverTransport: .unavailableOverTransport
            case .authExpired: .tokenExpired
            case .authMalformed: .tokenMalformed
            default: .other(code)
            }
    }
}
