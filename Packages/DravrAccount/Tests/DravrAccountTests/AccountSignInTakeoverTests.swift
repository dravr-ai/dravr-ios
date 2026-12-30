// ABOUTME: Tests a sign-in's robot check, its cancel and its waits: the page's last word, a close mid-step, a timeout.
// ABOUTME: Messages are the shapes dravr-platform's /sign-in-check page posts (`SignInCheckAppMessage`).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

private enum Route {
    static let login = "POST /api/providers/sciotte/login"
    static let choice = "POST /api/providers/sciotte/select-2fa"
    static let code = "POST /api/providers/sciotte/submit-otp"
    static let cancel = "POST /api/providers/sciotte/cancel"
    static let catalogue = "GET /api/providers/browser-signin"
    static let handOver = "POST /api/providers/browser-signin/garmin"
    static let cards = "GET /api/providers"
}

private let attempt = "attempt-0002"
/// The check's page, as a `takeover_required` answer links it.
private let checkPage = "https://app.dravr.ai/sign-in-check#token=t0k3n"
/// The cookie that answer hands the app for its web view.
private let checkCookie = "__Host-dravr_sign_in_check=s34led; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=600"

private func answer(_ object: [String: Any]) throws -> StubResponse {
    StubResponse(status: 200, body: try JSONSerialization.data(withJSONObject: object))
}

private func refusal(_ reason: String, status: Int = 400) throws -> StubResponse {
    let body: [String: Any] = ["code": "InvalidInput", "message": "refused", "details": ["reason": reason]]
    return StubResponse(status: status, body: try JSONSerialization.data(withJSONObject: body))
}

/// A server that answers a cancel and nothing else.
private let cancelOnly: @Sendable (RecordedRequest) -> StubResponse = { request in
    request.route == Route.cancel ? .status(200) : .status(404)
}

/// The answer of a sign-in a robot check stopped.
private func takeoverRequired() throws -> StubResponse {
    try answer([
        "status": "takeover_required", "provider": "garmin", "takeover_url": checkPage,
        "takeover_cookie": checkCookie,
    ])
}

/// What the page posts as the check ends with the step answer `body` at `status`.
private func closed(status: Int, body: String) -> String {
    #"{"type":"closed","outcome":{"type":"outcome","status_code":\#(status),"body":\#(body)}}"#
}

/// A transport that holds every credential sign-in until its task is cancelled, and says when
/// one has started.
///
/// A test double: the sign-in service can hold a login for minutes, which a stub answering at
/// once cannot show. Every other request goes to the live transport it wraps.
private final class HoldingTransport: HTTPTransport {
    private let wrapped: URLSessionTransport
    let started: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init(_ wrapped: URLSessionTransport) {
        self.wrapped = wrapped
        (started, continuation) = AsyncStream.makeStream()
    }

    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        guard request.url?.path().hasSuffix("/sciotte/login") == true else {
            return try await wrapped.data(for: request)
        }
        continuation.yield()
        do {
            try await Task.sleep(for: .seconds(3_600))
        } catch {
            throw .cancelled
        }
        throw .cancelled
    }

    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse) {
        try await wrapped.bytes(for: request)
    }
}

/// A transport whose credential sign-in gives up waiting, as the live one does when no answer
/// comes in time.
///
/// A test double: a real timeout takes twenty minutes. Every other request goes to the live
/// transport it wraps.
private struct TimingOutTransport: HTTPTransport {
    let wrapped: URLSessionTransport

    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        guard request.url?.path().hasSuffix("/sciotte/login") == true else {
            return try await wrapped.data(for: request)
        }
        throw .timedOut
    }

    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse) {
        try await wrapped.bytes(for: request)
    }
}

@Suite("Account sign-in: robot check, cancel and waits")
@MainActor
struct AccountSignInTakeoverTests {
    private let credentials = AccountCredentials(identifier: "athlete@example.com", password: "secret-password")
    private let origin = URL(string: "https://app.dravr.ai")

    private func check() throws -> SignInCheck {
        try #require(SignInCheck(address: checkPage, setCookie: checkCookie))
    }

    private func signIn(_ harness: AccountHarness) throws -> AccountSignInModel {
        struct CardList: Decodable {
            let providers: [ProviderCard]
        }
        let cards = try WireCoding.makeDecoder().decode(CardList.self, from: Fixture.providersAthlete.data())
        let card = try #require(cards.providers.first { $0.provider == "sciotte_garmin" })
        return AccountSignInModel(
            sources: DataSourcesModel(session: harness.session), target: .garmin, card: card,
            consents: ConnectConsents(), clock: ImmediateClock(), makeAttemptID: { attempt })
    }

    private func failure(_ cause: AccountSignInFailure.Cause, page: Bool = true) -> AccountSignInPhase {
        .failed(AccountSignInFailure(cause: cause, offersProviderPage: page, authorization: .garmin))
    }

    /// A sign-in whose credentials met a robot check, its page on screen.
    private func atCheck(_ routes: [String: StubResponse]) async throws -> (AccountHarness, AccountSignInModel) {
        var all = routes
        all[Route.login] = try takeoverRequired()
        let harness = try AccountHarness(routes: all)
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.phase == .takeover(try check()))
        return (harness, model)
    }

    @Test("a check on the credentials that ends on a code continues the same attempt with the code step")
    func takeoverEndsOnCode() async throws {
        let (harness, model) = try await atCheck([
            Route.code: try answer(["status": "connected", "provider": "sciotte_garmin"]),
            Route.cards: try .capture(200, .providersAthlete),
        ])
        await model.takeoverEnded(closed(status: 200, body: #"{"status":"otp_required"}"#), from: try #require(origin))
        #expect(model.phase == .code(rejected: false))

        await model.submit(code: "654321")
        #expect(model.phase == .connected)
        let code = try #require(harness.server.requests.first { $0.route == Route.code }?.jsonBody)
        #expect(code["attempt_id"] as? String == attempt)
        #expect(harness.server.routes == [Route.login, Route.code, Route.cards])
    }

    @Test("the check hands the web view the page and the cookie of this sign-in, for the page's host alone")
    func checkCarriesItsCookie() async throws {
        let (_, model) = try await atCheck([:])
        guard case .takeover(let check) = model.phase else {
            Issue.record("expected the check, got \(model.phase)")
            return
        }
        #expect(check.page.absoluteString == checkPage)
        let cookie = try #require(check.cookies.first)
        #expect(check.cookies.count == 1)
        #expect(cookie.name == "__Host-dravr_sign_in_check")
        #expect(cookie.value == "s34led")
        #expect(cookie.domain == "app.dravr.ai")
        #expect(cookie.path == "/")
        #expect(cookie.isSecure)
        #expect(cookie.isHTTPOnly)
    }

    @Test("neither the cookie nor the page's token shows when the phase is printed")
    func checkPrintsNothingSecret() async throws {
        let (_, model) = try await atCheck([:])
        for printed in ["\(model.phase)", String(reflecting: model.phase)] {
            #expect(!printed.contains("s34led"))
            #expect(!printed.contains("t0k3n"))
        }
    }

    @Test("an answer with no usable cookie opens no page, which could only refuse", arguments: [nil, ""])
    func checkWithoutCookie(cookie: String?) async throws {
        var body = ["status": "takeover_required", "provider": "garmin", "takeover_url": checkPage]
        body["takeover_cookie"] = cookie
        let harness = try AccountHarness(routes: [Route.login: try answer(body)])
        let model = try signIn(harness)
        await model.signIn(credentials)
        guard case .failed = model.phase else {
            Issue.record("expected a failure, got \(model.phase)")
            return
        }
    }

    @Test("a check the page says connected reads the cards again and ends connected")
    func takeoverConnects() async throws {
        let (harness, model) = try await atCheck([Route.cards: try .capture(200, .providersAthlete)])
        await model.takeoverEnded(#"{"type":"connected"}"#, from: try #require(origin))
        #expect(model.phase == .connected)
        #expect(harness.server.routes == [Route.login, Route.cards])
    }

    @Test(
        "a check that ends with no answer offers the provider's page and the authorization",
        arguments: [
            #"{"type":"closed"}"#,
            closed(status: 410, body: #"{"code":"Gone","message":"gone","details":{"reason":"takeover_ended"}}"#),
            closed(status: 500, body: "null"),
            closed(status: 200, body: #"{"unexpected":true}"#),
        ])
    func takeoverEndsWithNothing(message: String) async throws {
        let (_, model) = try await atCheck([:])
        await model.takeoverEnded(message, from: try #require(origin))
        #expect(model.phase == failure(.takeoverEnded))
    }

    @Test("a check that ends on a refusal is read as the same refusal of the credentials")
    func takeoverEndsOnRefusal() async throws {
        let (_, model) = try await atCheck([:])
        let body = #"{"code":"InvalidInput","message":"lapsed","details":{"reason":"login_flow_expired"}}"#
        await model.takeoverEnded(closed(status: 400, body: body), from: try #require(origin))
        #expect(model.phase == failure(.expired))
    }

    @Test("a message from another page than the check's, or that is not the page's, is not heard")
    func otherPagesIgnored() async throws {
        let (_, model) = try await atCheck([:])
        await model.takeoverEnded(#"{"type":"connected"}"#, from: try #require(URL(string: "https://sso.garmin.com")))
        await model.takeoverEnded(#"{"type":"connected"}"#, from: try #require(URL(string: "http://app.dravr.ai")))
        await model.takeoverEnded(#"{"type":"frame"}"#, from: try #require(origin))
        await model.takeoverEnded("not json", from: try #require(origin))
        #expect(model.phase == .takeover(try check()))
    }

    @Test("closing the sheet while the credentials are on their way cancels the attempt and changes nothing")
    func closeMidStep() async throws {
        var holding: HoldingTransport?
        let harness = try AccountHarness(
            transport: { live in
                let transport = HoldingTransport(live)
                holding = transport
                return transport
            }, cancelOnly)
        let transport = try #require(holding)
        let model = try signIn(harness)
        let step = Task { await model.signIn(credentials) }
        var started = transport.started.makeAsyncIterator()
        await started.next()
        #expect(model.phase == .signingIn)

        await model.close()
        await step.value
        #expect(model.phase == .signingIn)
        #expect(harness.server.routes == [Route.cancel])
        let cancel = try #require(harness.server.requests.first?.jsonBody)
        #expect(cancel["attempt_id"] as? String == attempt)
    }

    @Test("a step a cancel from elsewhere stopped fails with that refusal instead of waiting forever")
    func cancelledElsewhere() async throws {
        let harness = try AccountHarness(routes: [Route.login: try refusal("login_cancelled", status: 409)])
        let model = try signIn(harness)
        await model.signIn(credentials)
        guard case .failed(let failed) = model.phase, case .refused(let error, .credentials) = failed.cause else {
            Issue.record("expected the refusal, got \(model.phase)")
            return
        }
        #expect(error.apiError?.status == 409)
    }

    @Test("a credential step that gave up waiting asks the server to stop the attempt, then fails")
    func timeoutCancels() async throws {
        let harness = try AccountHarness(transport: { TimingOutTransport(wrapped: $0) }, cancelOnly)
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.phase == failure(.refused(.api(.transport(.timedOut)), during: .credentials)))
        #expect(harness.server.routes == [Route.cancel])
        let cancel = try #require(harness.server.requests.first?.jsonBody)
        #expect(cancel["attempt_id"] as? String == attempt)
    }

    @Test("every credential step waits twenty minutes for its answer, as the web does")
    func stepsWaitTwentyMinutes() async throws {
        let harness = try AccountHarness(routes: [
            Route.login: try answer(["status": "two_factor_choice", "options": [["id": "sms", "label": "SMS"]]]),
            Route.choice: try answer(["status": "otp_required"]),
            Route.code: try answer(["status": "failed", "error": "Invalid code"]),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        await model.choose(TwoFactorOption(id: "sms", label: "SMS"))
        await model.submit(code: "123456")
        #expect(harness.server.routes == [Route.login, Route.choice, Route.code])
        #expect(harness.server.requests.map(\.timeout) == [1_200, 1_200, 1_200])
        // Past the idle minute, so the transport serves each through its extended session, whose
        // whole-request limit must not cut the wait short.
        #expect(
            harness.server.requests.allSatisfy {
                $0.timeout > URLSessionTransport.idleTimeout
                    && $0.timeout <= URLSessionTransport.extendedResourceTimeout
            }, "a sign-in step's wait does not fit the transport's extended session")
    }

    @Test("a hand-over the server refuses as unavailable moves on from the refusal it threw")
    func handOverRefusalMovesOn() async throws {
        let harness = try AccountHarness(routes: [
            Route.login: try refusal("sign_in_unavailable"),
            Route.catalogue: try .capture(200, .browserSignIn),
            Route.handOver: try refusal("sign_in_unavailable", status: 503),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.landed(at: try #require(URL(string: "https://connect.garmin.com/modern/"))))
        await model.handOver([])
        #expect(model.phase == .authorize(.garmin))
    }

    @Test("a hand-over that failed on the network says the page failed, whatever an earlier write left")
    func handOverNetworkFailure() async throws {
        let harness = try AccountHarness(routes: [
            Route.login: try refusal("sign_in_unavailable"),
            Route.catalogue: try .capture(200, .browserSignIn),
            Route.handOver: .status(500),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.landed(at: try #require(URL(string: "https://connect.garmin.com/modern/"))))
        await model.handOver([])
        #expect(model.phase == failure(.providerPageFailed, page: false))
    }
}
