// ABOUTME: The data-source routes a native client can use: the cards, authorization start, key link, hand-over, consents.
// ABOUTME: Paths and bodies follow dravr-platform `crates/pierre-routes-auth/src/lib.rs` and its handlers.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

private struct CardList: Decodable {
    let providers: [ProviderCard]
}

private struct BrowserSignInCatalogue: Decodable {
    let providers: [BrowserSignIn]
}

private struct BrowserSignInBody: Encodable {
    let cookies: [BrowserSignInCookie]
    let noticeAccepted: Bool
    let consents: [String]

    enum CodingKeys: String, CodingKey {
        case cookies
        case noticeAccepted = "tos_consent"
        case consents
    }
}

private struct IntervalsKeyBody: Encodable {
    let athleteID: String
    let apiKey: String

    enum CodingKeys: String, CodingKey {
        case athleteID = "athlete_id"
        case apiKey = "api_key"
    }
}

/// The Intervals.icu account an API key linked.
public struct IntervalsLink: Decodable, Equatable, Sendable {
    /// The athlete the key belongs to.
    public struct Athlete: Decodable, Equatable, Sendable {
        /// The Intervals.icu athlete id.
        public let id: String
        /// The athlete's first name, when Intervals.icu gave one.
        public let name: String?
    }

    /// The linked athlete.
    public let athlete: Athlete
}

/// The account's answer to one consent to AI use: a provider's, or a consent class's.
public struct AIConsentState: Decodable, Equatable, Sendable {
    /// The provider or consent class asked about.
    public let provider: String
    /// `true` while given, `false` while not, `nil` for a key that asks no such consent.
    public let aiConsent: Bool?

    enum CodingKeys: String, CodingKey {
        case provider
        case aiConsent = "ai_consent"
    }
}

/// The data-source routes.
///
/// How each provider connects from this app:
///
/// | Provider | Way in |
/// |---|---|
/// | WHOOP, Wahoo | ``startAuthorization(provider:consents:)``, opened in a web authentication session |
/// | Strava, Garmin | the same when the card recommends it, otherwise the account sign-in |
/// | TrainingPeaks, COROS | the account sign-in only |
/// | Intervals.icu | ``linkIntervals(athleteID:apiKey:)``, or its authorization when the card offers it |
///
/// The account sign-in available here is the one the person runs in the app's own web view:
/// ``browserSignIns()`` says where, ``handOverBrowserSignIn(target:cookies:consents:)`` hands the
/// session to the server.
public struct ProviderEndpoints: Sendable {
    private enum Path {
        static let cards = "/api/providers"
        static let authorizationStart = "/api/oauth/mobile/init/"
        static let disconnectPrefix = "/api/oauth/providers/"
        static let disconnectSuffix = "/disconnect"
        static let intervalsLink = "/api/providers/intervals_icu/link-credentials"
        static let intervalsDisconnect = "/api/providers/intervals_icu/disconnect"
        static let browserSignIn = "/api/providers/browser-signin"
        static let consentPrefix = "/api/providers/"
        static let aiConsentSuffix = "/ai-consent"
        static let transferConsentSuffix = "/transfer-consent"
    }

    private enum Query {
        static let redirectURI = "redirect_uri"
        static let noticeAccepted = "tos_consent"
        static let signInBlocked = "sign_in_blocked"
        static let consents = "consents"
        static let yes = "true"
    }

    /// The card whose disconnect has a route of its own: it also withdraws the authorization at
    /// Intervals.icu and deletes a pasted key.
    private static let intervalsCardKey = "intervals_icu"

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Reads the provider cards (`GET /api/providers`), in the server's order.
    ///
    /// - Throws: ``AccountError``.
    public func cards() async throws(AccountError) -> [ProviderCard] {
        try await Wire.read(CardList.self, APIRequest(.get, Path.cards), admission: .anyStanding, through: session)
            .providers
    }

    /// Starts a provider's authorization (`GET /api/oauth/mobile/init/{provider}`) and returns
    /// the page to open. `provider` is the name ``ConnectStep/authorize(provider:)`` carries.
    ///
    /// - Throws: ``AccountError``. A 4xx whose `reason` is `no_seat` means the card changed: read the
    ///   cards again.
    public func startAuthorization(
        provider: String,
        consents: ConnectConsents = ConnectConsents()
    ) async throws(AccountError) -> AuthorizationStart {
        var query = [FormField(Query.redirectURI, ProviderAuthorization.redirectURI)]
        if consents.noticeAccepted {
            query.append(FormField(Query.noticeAccepted, Query.yes))
        }
        if consents.signInBlocked {
            query.append(FormField(Query.signInBlocked, Query.yes))
        }
        if !consents.offered.isEmpty {
            query.append(FormField(Query.consents, consents.offered.map(\.rawValue).sorted().joined(separator: ",")))
        }
        let path = try Route.path(Path.authorizationStart, provider)
        return try await Wire.read(
            AuthorizationStart.self, APIRequest(.get, path, query: query), admission: .anyStanding, through: session)
    }

    /// Disconnects the card with `cardKey`: the server withdraws the connection at the provider
    /// and deletes what it stored. Disconnecting a card that is not connected succeeds.
    ///
    /// - Throws: ``AccountError``.
    public func disconnect(cardKey: String) async throws(AccountError) {
        let path =
            cardKey == Self.intervalsCardKey
            ? Path.intervalsDisconnect
            : try Route.path(Path.disconnectPrefix, cardKey, Path.disconnectSuffix)
        try await Wire.perform(APIRequest(.delete, path), admission: .anyStanding, through: session)
    }

    /// Links Intervals.icu with an API key (`POST /api/providers/intervals_icu/link-credentials`).
    /// The server checks the pair with Intervals.icu before storing it; a rejected key is a 400.
    ///
    /// - Throws: ``AccountError``.
    public func linkIntervals(athleteID: String, apiKey: String) async throws(AccountError) -> IntervalsLink {
        let body = try Wire.body(IntervalsKeyBody(athleteID: athleteID, apiKey: apiKey))
        return try await Wire.read(
            IntervalsLink.self, APIRequest(.post, Path.intervalsLink, body: body), admission: .anyStanding,
            through: session)
    }

    /// Reads how each provider is signed in to from the app's own web view
    /// (`GET /api/providers/browser-signin`).
    ///
    /// - Throws: ``AccountError``.
    public func browserSignIns() async throws(AccountError) -> [BrowserSignIn] {
        try await Wire.read(
            BrowserSignInCatalogue.self, APIRequest(.get, Path.browserSignIn), admission: .anyStanding, through: session
        )
        .providers
    }

    /// Hands the server the session the person opened in the app's web view
    /// (`POST /api/providers/browser-signin/{target}`). The session is stored only once a read
    /// through it succeeds.
    ///
    /// - Throws: ``AccountError``.
    public func handOverBrowserSignIn(
        target: AccountSignInTarget,
        cookies: [BrowserSignInCookie],
        consents: ConnectConsents = ConnectConsents()
    ) async throws(AccountError) -> AccountSignInStep {
        let body = try Wire.body(
            BrowserSignInBody(
                cookies: cookies, noticeAccepted: consents.noticeAccepted,
                consents: consents.offered.map(\.rawValue).sorted()))
        let path = try Route.path(Path.browserSignIn + "/", target.rawValue)
        return try await Wire.read(
            AccountSignInStep.self, APIRequest(.post, path, body: body), admission: .anyStanding, through: session)
    }

    /// Reads the consent to AI use of `key`: a provider card's key, or a consent class
    /// (`GET /api/providers/{key}/ai-consent`).
    ///
    /// - Throws: ``AccountError``.
    public func aiConsent(for key: String) async throws(AccountError) -> AIConsentState {
        let path = try Route.path(Path.consentPrefix, key, Path.aiConsentSuffix)
        return try await Wire.read(
            AIConsentState.self, APIRequest(.get, path), admission: .anyStanding, through: session)
    }

    /// Gives (`PUT`) or withdraws (`DELETE`) the consent to AI use of `key`.
    ///
    /// - Throws: ``AccountError``.
    public func setAIConsent(_ granted: Bool, for key: String) async throws(AccountError) {
        let path = try Route.path(Path.consentPrefix, key, Path.aiConsentSuffix)
        try await Wire.perform(APIRequest(granted ? .put : .delete, path), admission: .anyStanding, through: session)
    }

    /// Gives (`PUT`) or withdraws (`DELETE`) the consent to Dravr sending `key` the person's
    /// data: Garmin's workout transfer. The card's `transferConsent` reads the answer back.
    ///
    /// - Throws: ``AccountError``.
    public func setTransferConsent(_ granted: Bool, for key: String) async throws(AccountError) {
        let path = try Route.path(Path.consentPrefix, key, Path.transferConsentSuffix)
        try await Wire.perform(APIRequest(granted ? .put : .delete, path), admission: .anyStanding, through: session)
    }
}
