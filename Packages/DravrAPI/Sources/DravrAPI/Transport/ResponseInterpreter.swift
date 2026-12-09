// ABOUTME: Turns an HTTP error response into an APIError by decoding whichever envelope it carries.
// ABOUTME: Reads the request id and Retry-After from the headers, with the body as the second source.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The API envelope, `crates/pierre-core/src/errors/mod.rs` (`ErrorResponse`).
private struct ServerEnvelope: Decodable {
    let code: ServerErrorCode
    let message: String
    let requestID: String?
    let details: JSONValue?
    let timestamp: String?

    enum CodingKeys: String, CodingKey {
        case code
        case message
        case requestID = "request_id"
        case details
        case timestamp
    }
}

/// The OAuth envelope, `crates/pierre-auth/src/dto/auth.rs` (`OAuth2ErrorResponse`).
private struct OAuthEnvelope: Decodable {
    let error: OAuthErrorCode
    let errorDescription: String?
    let reason: OAuthDenialReason?

    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
        case reason
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        error = try container.decode(OAuthErrorCode.self, forKey: .error)
        errorDescription = try container.decodeIfPresent(String.self, forKey: .errorDescription)
        // A reason that is not a string says nothing the app can act on; the refusal still reads.
        reason = try? container.decodeIfPresent(OAuthDenialReason.self, forKey: .reason)
    }
}

/// Reads error responses.
///
/// Two envelopes exist on the wire and a route can answer with either: `/oauth/token` uses the
/// OAuth one for a refused grant and the API one for a fault raised past its own error mapping.
/// So the body decides, not the path.
enum ResponseInterpreter {
    /// The `details` members the client reads.
    private enum DetailKey {
        static let reason = "reason"
        static let retryAfterSeconds = "retry_after_secs"
    }

    /// The request id the server stamped on `response`.
    static func requestID(of response: HTTPURLResponse) -> String? {
        response.value(forHTTPHeaderField: HTTPHeader.requestID)
    }

    /// The error an unsuccessful `response` with `body` stands for.
    static func failure(response: HTTPURLResponse, body: Data) -> APIError {
        failure(
            status: response.statusCode, body: body, headerRequestID: requestID(of: response),
            headerRetryAfter: retryAfter(
                header: response.value(forHTTPHeaderField: HTTPHeader.retryAfter), status: response.statusCode))
    }

    /// The error an unsuccessful `status` with `body` stands for, with what the headers said.
    static func failure(status: Int, body: Data, headerRequestID: String?, headerRetryAfter: Duration?) -> APIError {
        let decoder = WireCoding.makeDecoder()

        // Each envelope is tried in turn; a body that is neither is a proxy's page, which the
        // last return reports by status alone.
        if let envelope = try? decoder.decode(ServerEnvelope.self, from: body) {
            let bodyRetryAfter = retryAfter(
                seconds: envelope.details?[DetailKey.retryAfterSeconds]?.numberValue, status: status)
            return .server(
                ServerError(
                    status: status,
                    code: envelope.code,
                    message: envelope.message,
                    reason: envelope.details?[DetailKey.reason]?.stringValue,
                    details: envelope.details,
                    requestID: headerRequestID ?? envelope.requestID,
                    timestamp: envelope.timestamp.flatMap(WireCoding.timestamp),
                    retryAfter: headerRetryAfter ?? bodyRetryAfter
                ))
        }
        if let envelope = try? decoder.decode(OAuthEnvelope.self, from: body) {
            return .oauth(
                OAuthError(
                    status: status,
                    code: envelope.error,
                    description: envelope.errorDescription,
                    reason: envelope.reason,
                    requestID: headerRequestID,
                    retryAfter: headerRetryAfter
                ))
        }
        return .unexpectedStatus(status: status, requestID: headerRequestID, retryAfter: headerRetryAfter)
    }

    /// The wait a `Retry-After` header asks for. The server writes whole seconds; any other
    /// form is ignored, and so is the header on a status that waiting does not lift.
    static func retryAfter(header: String?, status: Int) -> Duration? {
        guard let header, let seconds = Double(header.trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        return retryAfter(seconds: seconds, status: status)
    }

    private static func retryAfter(seconds: Double?, status: Int) -> Duration? {
        guard let seconds, seconds.isFinite, seconds >= 0,
            status == HTTPStatus.tooManyRequests || status == HTTPStatus.serviceUnavailable
        else {
            return nil
        }
        return .seconds(seconds)
    }
}

extension APIError {
    /// The error an unsuccessful `status` and its `body` stand for when they arrive other than as
    /// an HTTP response: a provider sign-in's robot check ends with the sign-in step's answer
    /// carried in a message of its page. Read exactly as a response with no headers is read.
    public init(status: Int, body: Data) {
        self = ResponseInterpreter.failure(status: status, body: body, headerRequestID: nil, headerRetryAfter: nil)
    }
}
