// ABOUTME: The hosted sign-in as pure steps: build the authorize URL, then read the callback it returns to.
// ABOUTME: Authorization code + PKCE as the server's first-party client `dravr-mobile`; no password in the app.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrFoundation
public import Foundation

/// The identity the app signs in with. The server hard-codes all of it for its mobile client
/// (`crates/pierre-auth/src/oauth2_server/first_party.rs`), so none is configurable here.
public enum FirstPartyClient {
    /// The OAuth client id of Dravr's mobile app.
    public static let clientID = "dravr-mobile"
    /// Where the server sends the person back. Matched exactly by the server.
    public static let redirectURI = "dravr://auth/callback"
    /// The URL scheme of ``redirectURI``, which the web authentication session listens for.
    public static let callbackScheme = "dravr"
    /// The scope that asks for a refresh token beside the access token.
    public static let offlineAccessScope = "offline_access"

    static let callbackHost = "auth"
    static let callbackPath = "/callback"
}

/// A sign-in the app has started: the page to open, and what to keep until the person returns.
public struct SignInRequest: Equatable, Sendable {
    /// The hosted sign-in page: `/oauth2/authorize` on the API's origin.
    public let authorizeURL: URL
    /// The PKCE verifier, sent with the code. It never leaves the device before then.
    public let codeVerifier: String
    /// The value that must come back unchanged on the callback.
    public let state: String
    /// The issuer the callback must name: the server the request was sent to.
    public let issuer: String
}

/// Why a sign-in did not produce a session. Closing the sign-in sheet is not one of these.
public enum SignInError: Error, Equatable, Sendable {
    /// The authorize URL could not be built from the configured base URL.
    case invalidAuthorizeURL
    /// The web authentication session could not be shown or failed, with the system's error code.
    case presentation(code: Int)
    /// The callback is not for this app's redirect URI.
    case foreignCallback
    /// The callback's `state` is not the one this sign-in sent: it was not started here.
    case stateMismatch
    /// The callback's `iss` is missing or names another server (RFC 9207).
    case issuerMismatch
    /// The server refused the authorization and said why.
    case refused(code: String, description: String?)
    /// The callback carried neither a code nor an error.
    case missingCode
    /// The server refused this install's App Attest evidence, or refused a sign-in without any.
    case deviceIntegrityRefused
    /// Redeeming the code failed.
    case exchange(APIError)

    /// A short description for a log line. Never the callback URL, the code or the state.
    public var logLabel: String {
        switch self {
        case .invalidAuthorizeURL: "invalid authorize URL"
        case .presentation(let code): "web session failed (\(code))"
        case .foreignCallback: "foreign callback"
        case .stateMismatch: "state mismatch"
        case .issuerMismatch: "issuer mismatch"
        case .refused(let code, _): "refused (\(code))"
        case .missingCode: "no code"
        case .deviceIntegrityRefused: "device integrity refused"
        case .exchange(let error): "exchange failed: \(error.logLabel)"
        }
    }
}

/// The two pure halves of the hosted sign-in.
///
/// ```swift
/// let request = try HostedSignIn.begin(configuration: configuration, locale: locale, random: SystemRandomBytes())
/// let callback = try await web.authenticate(at: request.authorizeURL, callbackScheme: FirstPartyClient.callbackScheme)
/// let code = try HostedSignIn.readCallback(callback, for: request)
/// ```
public enum HostedSignIn {
    private enum Path {
        static let authorize = "/oauth2/authorize"
    }

    private enum Parameter {
        static let responseType = "response_type"
        static let clientID = "client_id"
        static let redirectURI = "redirect_uri"
        static let codeChallenge = "code_challenge"
        static let codeChallengeMethod = "code_challenge_method"
        static let state = "state"
        static let prompt = "prompt"
        static let uiLocales = "ui_locales"
        static let code = "code"
        static let error = "error"
        static let errorDescription = "error_description"
        static let issuer = "iss"
    }

    private enum Value {
        static let codeResponse = "code"
        /// Always ask for the password: signing out of the app must not let the next sign-in
        /// land in the account the browser still remembers.
        static let loginPrompt = "login"
    }

    /// Starts a sign-in: a fresh PKCE pair and `state`, and the hosted page to open with them.
    ///
    /// - Throws: ``SignInError/invalidAuthorizeURL`` when the base URL cannot carry the path.
    public static func begin(
        configuration: AppConfiguration,
        locale: ClientLocale,
        random: any RandomBytesGenerating
    ) throws(SignInError) -> SignInRequest {
        let verifier = PKCE.makeVerifier(random: random)
        let state = PKCE.makeState(random: random)
        var query = [
            FormField(Parameter.responseType, Value.codeResponse),
            FormField(Parameter.clientID, FirstPartyClient.clientID),
            FormField(Parameter.redirectURI, FirstPartyClient.redirectURI),
            FormField(Parameter.codeChallenge, PKCE.challenge(for: verifier)),
            FormField(Parameter.codeChallengeMethod, PKCE.challengeMethod),
            FormField(Parameter.state, state),
            FormField(Parameter.prompt, Value.loginPrompt),
        ]
        if let uiLocale = locale.uiLocale {
            query.append(FormField(Parameter.uiLocales, uiLocale))
        }
        let authorize = APIRequest(.get, Path.authorize, query: query)
        guard let url = RequestBuilder.url(for: authorize, baseURL: configuration.baseURL) else {
            throw .invalidAuthorizeURL
        }
        return SignInRequest(
            authorizeURL: url, codeVerifier: verifier, state: state, issuer: issuer(of: configuration.baseURL))
    }

    /// Reads the callback the hosted page returned to and returns the authorization code.
    ///
    /// Checks, in order: the URL is this app's redirect URI; `state` is the one sent; `iss` names
    /// the server the request went to; the server did not refuse; a code is present. `state` and
    /// `iss` come first so nothing in a callback this sign-in did not start is ever acted on.
    ///
    /// - Throws: ``SignInError`` naming the first check that failed.
    public static func readCallback(_ url: URL, for request: SignInRequest) throws(SignInError) -> String {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme?.lowercased() == FirstPartyClient.callbackScheme,
            components.host == FirstPartyClient.callbackHost,
            components.path == FirstPartyClient.callbackPath
        else {
            throw .foreignCallback
        }
        let items = components.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }
        guard value(Parameter.state) == request.state else {
            throw .stateMismatch
        }
        guard let issuer = value(Parameter.issuer), trimmingSlashes(issuer) == request.issuer else {
            throw .issuerMismatch
        }
        if let error = value(Parameter.error), !error.isEmpty {
            throw .refused(code: error, description: value(Parameter.errorDescription))
        }
        guard let code = value(Parameter.code), !code.isEmpty else {
            throw .missingCode
        }
        return code
    }

    /// The issuer identifier of the server at `baseURL`: the URL itself, without a trailing
    /// slash. The server's issuer is its `OAUTH2_ISSUER_URL`, else its `BASE_URL`, which is the
    /// address the app is configured with.
    static func issuer(of baseURL: URL) -> String {
        trimmingSlashes(baseURL.absoluteString)
    }

    private static func trimmingSlashes(_ text: String) -> String {
        var trimmed = text
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }
}
