// ABOUTME: A provider authorization from a native client: the start the server answers and the return it redirects to.
// ABOUTME: Shapes follow dravr-platform `crates/pierre-routes-auth/src/oauth.rs` and `pierre-services/src/oauth_redirects.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// What the person agreed to before an authorization starts.
public struct ConnectConsents: Equatable, Sendable {
    /// Whether the person accepted the provider's notice (`ConnectPlan.noticeRequired(for:)`).
    public var noticeAccepted: Bool
    /// The offered consents the person ticked.
    public var offered: Set<OfferedConsent>
    /// Whether this start follows an account sign-in the provider blocked, so the server answers
    /// with the authorization and not with that sign-in again.
    public var signInBlocked: Bool

    /// Creates the answers; by default nothing was asked and nothing was given.
    public init(noticeAccepted: Bool = false, offered: Set<OfferedConsent> = [], signInBlocked: Bool = false) {
        self.noticeAccepted = noticeAccepted
        self.offered = offered
        self.signInBlocked = signInBlocked
    }
}

/// The answer of `GET /api/oauth/mobile/init/{provider}`.
public struct AuthorizationStart: Decodable, Equatable, Sendable {
    /// The page to open in a web authentication session: the provider's authorization, or the
    /// server's hosted sign-in when the stored authorization is dead.
    public let authorizationURL: URL
    /// The provider the start was for.
    public let provider: String
    /// The server's state for the authorization. Absent when the page is the hosted sign-in.
    public let state: String?

    enum CodingKeys: String, CodingKey {
        case authorizationURL = "authorization_url"
        case provider
        case state
    }

    /// Decodes the start, refusing a page that is not a web page: the URL is handed to a browser
    /// session, and only `https`, or `http` for a local server, belongs there.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .authorizationURL)
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
            ProviderAuthorization.webSchemes.contains(scheme), url.host() != nil
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .authorizationURL, in: container, debugDescription: "not a web URL")
        }
        authorizationURL = url
        provider = try container.decode(String.self, forKey: .provider)
        state = try container.decodeIfPresent(String.self, forKey: .state)
    }
}

/// The record a deleted account left on the identity an authorization returned with.
public struct RefusedTombstone: Equatable, Sendable {
    /// The tombstone `POST /api/user/import-tombstones/clear` clears.
    public let id: String
    /// When the deleted account's data was deleted, as the server wrote it.
    public let deletedAt: String?
}

/// What the server said when it redirected back to the app after an authorization.
///
/// The server is the truth either way: the cards are read again whatever this says.
public enum AuthorizationReturn: Equatable, Sendable {
    /// The provider is connected.
    case connected(provider: String?)
    /// The person cancelled at the provider, the provider refused, or the exchange failed.
    /// `error` is the provider's error, `cancelled`, or the server's category for the failure.
    case refused(provider: String?, error: String?, tombstone: RefusedTombstone?)
    /// The redirect named no outcome.
    case unreported
}

/// The constants and the return parser of a provider authorization.
public enum ProviderAuthorization {
    /// Where the server sends the browser back after an authorization. The server accepts any
    /// URL of the app's scheme here (`FirstPartyClient.callbackScheme`); this is the one the
    /// web authentication session returns with.
    public static let redirectURI = "dravr://oauth-callback"

    static let webSchemes: Set<String> = ["https", "http"]

    private enum Parameter {
        static let provider = "provider"
        static let success = "success"
        static let error = "error"
        static let tombstoneID = "tombstone_id"
        static let deletedAt = "deleted_at"
    }

    /// Reads the URL the web authentication session returned with.
    public static func readReturn(_ url: URL) -> AuthorizationReturn {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }
        let provider = value(Parameter.provider)
        switch value(Parameter.success) {
        case "true":
            return .connected(provider: provider)
        case "false":
            let tombstone = value(Parameter.tombstoneID).map {
                RefusedTombstone(id: $0, deletedAt: value(Parameter.deletedAt))
            }
            return .refused(provider: provider, error: value(Parameter.error), tombstone: tombstone)
        default:
            return .unreported
        }
    }
}
