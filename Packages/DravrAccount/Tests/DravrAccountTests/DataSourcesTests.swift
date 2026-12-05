// ABOUTME: Tests the data sources against the captured provider cards: decoding, the connect plan, the routes sent.
// ABOUTME: Every card is the one a live server served; the requests are checked against the platform's routes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

@Suite("Data sources")
@MainActor
struct DataSourcesTests {
    private static let cardsRoute = "GET /api/providers"

    private func loadedCards() async throws -> (AccountHarness, DataSourcesModel) {
        let harness = try AccountHarness(routes: [Self.cardsRoute: try .capture(200, .providers)])
        let model = DataSourcesModel(session: harness.session)
        await model.load()
        return (harness, model)
    }

    private func card(_ key: String, in model: DataSourcesModel) throws -> ProviderCard {
        try #require(model.cards.value?.first { $0.provider == key })
    }

    @Test("the captured cards decode in the server's order")
    func decodesCards() async throws {
        let (_, model) = try await loadedCards()
        let keys = try #require(model.cards.value).map(\.provider)
        #expect(
            keys == [
                "sciotte", "sciotte_garmin", "sciotte_trainingpeaks", "sciotte_coros", "whoop", "intervals_icu",
                "wahoo",
            ])
        #expect(model.cards.error == nil)
        let strava = try card("sciotte", in: model)
        #expect(strava.displayName == "Strava")
        #expect(strava.connected)
        #expect(strava.connectedBackend == "strava")
        #expect(strava.connectionType == .oauth)
        #expect(strava.recommendedBackend == .mirror)
        #expect(strava.seatsLeft == 0)
        #expect(strava.history.archiveSource == "strava_archive")
        let trainingPeaks = try card("sciotte_trainingpeaks", in: model)
        #expect(trainingPeaks.accountRole == .coach)
        #expect(trainingPeaks.connectionType == .manual)
        let garmin = try card("sciotte_garmin", in: model)
        #expect(garmin.aiConsent == false)
        #expect(garmin.transferConsent == false)
        #expect(garmin.connectionType == nil)
    }

    @Test(
        "each captured card connects the way the web's connect plan says",
        arguments: [
            ("sciotte", ConnectStep.accountSignIn(.strava)),
            ("sciotte_garmin", .accountSignIn(.garmin)),
            ("sciotte_trainingpeaks", .accountSignIn(.trainingpeaks)),
            ("sciotte_coros", .accountSignIn(.coros)),
            ("whoop", .authorize(provider: "whoop")),
            ("intervals_icu", .intervals(.key)),
            ("wahoo", .authorize(provider: "wahoo")),
        ])
    func connectStep(key: String, expected: ConnectStep) async throws {
        let (_, model) = try await loadedCards()
        #expect(ConnectPlan.step(for: try card(key, in: model)) == expected)
    }

    @Test("a card shows its status, the notice it owes and the consents it offers")
    func cardStatus() async throws {
        let (_, model) = try await loadedCards()
        #expect(ConnectPlan.status(of: try card("sciotte", in: model)) == .connected)
        #expect(ConnectPlan.status(of: try card("sciotte_trainingpeaks", in: model)) == .connected)
        #expect(ConnectPlan.status(of: try card("whoop", in: model)) == .connect)
        #expect(ConnectPlan.noticeRequired(for: try card("whoop", in: model)))
        #expect(!ConnectPlan.noticeRequired(for: try card("wahoo", in: model)))
        #expect(
            ConnectPlan.offeredConsents(for: try card("sciotte_garmin", in: model)) == [
                .garminAI, .garminWorkoutTransfer,
            ])
        #expect(ConnectPlan.offeredConsents(for: try card("whoop", in: model)).isEmpty)
        #expect(ConnectPlan.historySignIn(for: try card("sciotte", in: model)) == nil)
    }

    @Test("a disconnect names the card, Intervals.icu takes its own route, and the cards are read again")
    func disconnect() async throws {
        let harness = try AccountHarness(routes: [
            Self.cardsRoute: try .capture(200, .providers),
            "DELETE /api/oauth/providers/sciotte_garmin/disconnect": .status(204),
            "DELETE /api/providers/intervals_icu/disconnect": .status(204),
        ])
        let model = DataSourcesModel(session: harness.session)
        await model.load()
        #expect(await model.disconnect(try card("sciotte_garmin", in: model)))
        #expect(await model.disconnect(try card("intervals_icu", in: model)))
        #expect(
            harness.server.routes == [
                Self.cardsRoute, "DELETE /api/oauth/providers/sciotte_garmin/disconnect", Self.cardsRoute,
                "DELETE /api/providers/intervals_icu/disconnect", Self.cardsRoute,
            ])
        #expect(model.action.error == nil)
    }

    @Test("an authorization start carries the app's return URL, the notice and the offered consents")
    func authorizationStart() async throws {
        let start = "GET /api/oauth/mobile/init/garmin"
        let harness = try AccountHarness(routes: [start: .status(500)])
        let model = DataSourcesModel(session: harness.session)
        let consents = ConnectConsents(noticeAccepted: true, offered: [.garminWorkoutTransfer, .garminAI])
        let web = UnreachableWebAuthentication()
        let outcome = await model.authorize("garmin", consents: consents, presenting: web)
        #expect(outcome == .failed)
        let request = try #require(harness.server.requests.first)
        #expect(request.route == start)
        #expect(
            request.query == [
                "redirect_uri": "dravr://oauth-callback", "tos_consent": "true",
                "consents": "garmin,garmin_workout_transfer",
            ])
        #expect(request.header("X-Client-Platform") == "mobile")
        #expect(model.action.error?.apiError?.status == 500)
    }

    @Test("an authorization opens the page the start named, and the return reloads the cards")
    func authorizationSucceeds() async throws {
        let start = "GET /api/oauth/mobile/init/garmin"
        let harness = try AccountHarness(routes: [
            start: try .capture(200, .authorizationStart),
            Self.cardsRoute: try .capture(200, .providers),
        ])
        let model = DataSourcesModel(session: harness.session)
        let returned = try #require(URL(string: "dravr://oauth-callback/?provider=garmin&success=true"))
        let web = ReturningWebAuthentication(callback: returned)
        let outcome = await model.authorize("garmin", presenting: web)
        #expect(outcome == .returned(.connected(provider: "garmin")))
        #expect(harness.server.routes == [start, Self.cardsRoute])
        #expect(web.opened.withLock { $0 }?.host() == "127.0.0.1")
        #expect(web.opened.withLock { $0 }?.path() == "/oauth2Confirm")
        #expect(web.scheme.withLock { $0 } == FirstPartyClient.callbackScheme)
        #expect(model.cards.value?.count == 7)
        #expect(model.action.error == nil)
        #expect(!model.action.isSaving)
    }

    @Test("a start refused for want of a seat reloads the cards, which then show the seat gone")
    func noSeatReloads() async throws {
        let start = "GET /api/oauth/mobile/init/garmin"
        let harness = try AccountHarness(routes: [
            start: try .capture(503, .authorizationNoSeat),
            Self.cardsRoute: try .capture(200, .providersNoSeat),
        ])
        let model = DataSourcesModel(session: harness.session)
        let outcome = await model.authorize("garmin", presenting: UnreachableWebAuthentication())
        #expect(outcome == .planChanged)
        #expect(harness.server.routes == [start, Self.cardsRoute])
        #expect(model.action.error?.apiError?.status == 503)
        let garmin = try card("sciotte_garmin", in: model)
        #expect(garmin.seatsLeft == 0)
    }

    @Test(
        "a start whose page is not a web page is refused before any sheet opens",
        arguments: ["dravr://oauth-callback", "javascript:alert(1)", "file:///etc/hosts"])
    func startRefusesNonWebPage(page: String) async throws {
        let start = "GET /api/oauth/mobile/init/garmin"
        let body = try JSONSerialization.data(withJSONObject: ["authorization_url": page, "provider": "garmin"])
        let harness = try AccountHarness(routes: [start: StubResponse(status: 200, body: body)])
        let model = DataSourcesModel(session: harness.session)
        #expect(await model.authorize("garmin", presenting: UnreachableWebAuthentication()) == .failed)
        guard case .api(.decoding) = model.action.error else {
            Issue.record("expected a decoding failure, got \(String(describing: model.action.error))")
            return
        }
        #expect(harness.server.routes == [start])
    }

    @Test("a second connect while one is in flight sends nothing and says so")
    func secondConnectIsBusy() async throws {
        let start = "GET /api/oauth/mobile/init/garmin"
        let harness = try AccountHarness(routes: [start: .status(500)])
        let model = DataSourcesModel(session: harness.session)
        async let first = model.authorize("garmin", presenting: UnreachableWebAuthentication())
        async let second = model.authorize("garmin", presenting: UnreachableWebAuthentication())
        let outcomes = await [first, second]
        #expect(outcomes.contains(.busy))
        #expect(harness.server.routes == [start])
    }

    @Test("a browser sign-in hands over each cookie's flags, the notice and the sorted consents")
    func browserHandOverBody() async throws {
        // The local stack answered this route 500: its sciotte refused the server's call.
        let route = "POST /api/providers/browser-signin/garmin"
        let harness = try AccountHarness(routes: [route: .status(500)])
        let model = DataSourcesModel(session: harness.session)
        let cookie = BrowserSignInCookie(
            name: "SESSIONID", value: "v", domain: ".garmin.com", path: "/", secure: true, httpOnly: true,
            expires: nil)
        let consents = ConnectConsents(noticeAccepted: true, offered: [.garminWorkoutTransfer, .garminAI])
        await #expect(throws: AccountError.self) {
            try await model.handOverBrowserSignIn(target: .garmin, cookies: [cookie], consents: consents)
        }
        let body = try #require(harness.server.requests.first?.jsonBody)
        #expect(body["tos_consent"] as? Bool == true)
        #expect(body["consents"] as? [String] == ["garmin", "garmin_workout_transfer"])
        let sent = try #require((body["cookies"] as? [[String: Any]])?.first)
        #expect(sent["http_only"] as? Bool == true)
        #expect(sent["secure"] as? Bool == true)
        #expect(sent["domain"] as? String == ".garmin.com")
        #expect(model.action.error?.apiError?.status == 500)
    }

    @Test("the browser sign-in catalogue decodes its providers beside the extension's store listings")
    func browserSignInCatalogue() async throws {
        let route = "GET /api/providers/browser-signin"
        let harness = try AccountHarness(routes: [route: try .capture(200, .browserSignIn)])
        let model = DataSourcesModel(session: harness.session)
        await model.loadBrowserSignIns()
        #expect(model.browserSignIns.error == nil)
        let garmin = try #require(model.browserSignIns.value?.first)
        #expect(model.browserSignIns.value?.count == 1)
        #expect(garmin.provider == "garmin")
        #expect(garmin.loginURL == "https://sso.garmin.com/portal/sso/en-US/sign-in")
        #expect(garmin.successPatterns == ["/app", "/modern"])
        #expect(garmin.cookieDomain == "garmin.com")
        #expect(harness.server.routes == [route])
    }

    @Test("a consent change gives with PUT, withdraws with DELETE, and reads the cards again")
    func consents() async throws {
        let harness = try AccountHarness(routes: [
            Self.cardsRoute: try .capture(200, .providers),
            "PUT /api/providers/sciotte_garmin/ai-consent": .status(200),
            "DELETE /api/providers/sciotte_garmin/transfer-consent": .status(200),
        ])
        let model = DataSourcesModel(session: harness.session)
        await model.load()
        let garmin = try card("sciotte_garmin", in: model)
        #expect(await model.setAIConsent(true, for: garmin))
        #expect(await model.setTransferConsent(false, for: garmin))
        #expect(
            harness.server.routes == [
                Self.cardsRoute, "PUT /api/providers/sciotte_garmin/ai-consent", Self.cardsRoute,
                "DELETE /api/providers/sciotte_garmin/transfer-consent", Self.cardsRoute,
            ])
    }

    @Test("the Intervals.icu key link sends the pair under the server's field names")
    func intervalsKey() async throws {
        let link = "POST /api/providers/intervals_icu/link-credentials"
        let harness = try AccountHarness(routes: [link: .status(400)])
        let model = DataSourcesModel(session: harness.session)
        #expect(await model.linkIntervals(athleteID: "i123456", apiKey: "key") == nil)
        let body = try #require(harness.server.requests.first?.jsonBody)
        #expect(body["athlete_id"] as? String == "i123456")
        #expect(body["api_key"] as? String == "key")
        #expect(model.action.error?.apiError?.status == 400)
    }

    @Test(
        "the return URL says how the authorization ended",
        arguments: [
            ("dravr://oauth-callback?provider=wahoo&success=true", AuthorizationReturn.connected(provider: "wahoo")),
            (
                "dravr://oauth-callback?provider=wahoo&success=false&error=cancelled",
                .refused(provider: "wahoo", error: "cancelled", tombstone: nil)
            ),
            (
                "dravr://oauth-callback?provider=strava&success=false&error=x&tombstone_id=t1&deleted_at=d",
                .refused(provider: "strava", error: "x", tombstone: RefusedTombstone(id: "t1", deletedAt: "d"))
            ),
            ("dravr://oauth-callback", .unreported),
        ])
    func authorizationReturn(url: String, expected: AuthorizationReturn) throws {
        #expect(ProviderAuthorization.readReturn(try #require(URL(string: url))) == expected)
    }
}

/// A `WebAuthenticating` for a flow that must stop before any sheet opens.
///
/// A test double: the real web authentication session needs a window and a person. A test using
/// it fails if the model reaches the sheet.
struct UnreachableWebAuthentication: WebAuthenticating {
    @MainActor
    func authenticate(at url: URL, callbackScheme: String) async throws(WebAuthenticationError) -> URL {
        Issue.record("the sheet opened")
        throw .cancelled
    }
}

/// A `WebAuthenticating` that returns the URL the server redirected to, as the system sheet does
/// once the provider sends the browser back.
///
/// A test double: the real web authentication session needs a window and a person. Its callback
/// is the redirect a live authorization ended with.
final class ReturningWebAuthentication: WebAuthenticating, Sendable {
    let callback: URL
    /// The page the model asked the sheet to open.
    let opened = Mutex<URL?>(nil)
    /// The callback scheme the model asked the sheet to wait for.
    let scheme = Mutex<String?>(nil)

    init(callback: URL) {
        self.callback = callback
    }

    @MainActor
    func authenticate(at url: URL, callbackScheme: String) async throws(WebAuthenticationError) -> URL {
        opened.withLock { $0 = url }
        scheme.withLock { $0 = callbackScheme }
        return callback
    }
}
