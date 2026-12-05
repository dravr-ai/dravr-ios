// ABOUTME: How a provider's robot check ended, read from what the /sign-in-check page posts to the app that loaded it.
// ABOUTME: The Swift reading of `SignInCheckAppMessage` in dravr-platform `@pierre/shared-types`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
public import Foundation

/// How a robot check the person answered in the app's web view ended.
///
/// The platform's `/sign-in-check` page runs the check and, as it ends, posts one JSON message to
/// the app that loaded it through the `dravrSignInCheck` script message handler
/// (`SignInCheckAppMessage` in dravr-platform `@pierre/shared-types`): `{"type":"connected"}`, or
/// `{"type":"closed"}` carrying the sign-in step's answer when one arrived, and a bare `closed` when
/// its link carries no token
/// (`"outcome": {"type":"outcome","status_code":…,"body":…}`). The answer is read as the same
/// answer to the credential step: a status below 400 is a step, any other a refusal, and a
/// refusal whose `details.reason` is `takeover_ended` (or that carries no body) an end with
/// nothing to say.
public enum TakeoverEnd: Equatable, Sendable {
    /// The sign-in connected.
    case connected
    /// The sign-in's next step: a code, a second-factor choice, a refusal in the provider's words…
    case answer(AccountSignInStep)
    /// The server refused the sign-in.
    case refusal(AccountError)
    /// The check ended with no answer: its connection closed, or the service no longer held it.
    case ended

    private enum Kind {
        static let connected = "connected"
        static let closed = "closed"
        static let outcome = "outcome"
    }

    private enum Key {
        static let type = "type"
        static let outcome = "outcome"
        static let statusCode = "status_code"
        static let body = "body"
        static let status = "status"
        static let details = "details"
        static let reason = "reason"
    }

    /// The first status that is a refusal.
    private static let firstRefusalStatus = 400
    /// `details.reason` of a check that ended with nothing to say (`SCIOTTE_TAKEOVER_ENDED`).
    private static let endedReason = "takeover_ended"

    /// Reads the page's `message`; `nil` for anything that is not one of its two messages.
    public init?(message: String) {
        // A message that is not JSON is none of the page's: absence is the answer, not an error.
        guard let document = try? WireCoding.makeDecoder().decode(JSONValue.self, from: Data(message.utf8)) else {
            return nil
        }
        switch document[Key.type]?.stringValue {
        case Kind.connected:
            self = .connected
        case Kind.closed:
            self = Self.closed(outcome: document[Key.outcome])
        default:
            return nil
        }
    }

    /// What a `closed` message's `outcome` means; an outcome that is not one is an end with no answer.
    private static func closed(outcome: JSONValue?) -> Self {
        guard let outcome, outcome[Key.type]?.stringValue == Kind.outcome,
            let number = outcome[Key.statusCode]?.numberValue, let status = Int(exactly: number)
        else {
            return .ended
        }
        let body = outcome[Key.body] ?? .null
        let data: Data
        do {
            data = try WireCoding.makeEncoder().encode(body)
        } catch {
            return .ended
        }
        guard status >= firstRefusalStatus else {
            // A body with no step status, or one this app does not know, has nothing to follow.
            guard body[Key.status]?.stringValue != nil,
                let step = try? WireCoding.makeDecoder().decode(AccountSignInStep.self, from: data)
            else {
                return .ended
            }
            return .answer(step)
        }
        if body == .null || body[Key.details]?[Key.reason]?.stringValue == endedReason {
            return .ended
        }
        return .refusal(.api(APIError(status: status, body: data)))
    }

    /// Whether a message posted by the page at `origin` comes from the check opened at `page`:
    /// the same scheme, host and port. Any other page in the web view (the provider's own) is not
    /// heard.
    public static func isPosted(from origin: URL, by page: URL) -> Bool {
        origin.scheme?.lowercased() == page.scheme?.lowercased()
            && origin.host()?.lowercased() == page.host()?.lowercased()
            && effectivePort(origin) == effectivePort(page)
    }

    /// The port `url` reaches, its scheme's default when it names none.
    private static func effectivePort(_ url: URL) -> Int? {
        if let port = url.port {
            return port
        }
        switch url.scheme?.lowercased() {
        case "https": return defaultHTTPSPort
        case "http": return defaultHTTPPort
        default: return nil
        }
    }

    private static let defaultHTTPSPort = 443
    private static let defaultHTTPPort = 80
}
