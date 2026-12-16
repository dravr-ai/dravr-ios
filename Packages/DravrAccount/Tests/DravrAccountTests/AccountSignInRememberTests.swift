// ABOUTME: Tests a provider sign-in whose session ends within hours unless "Remember Me" was ticked on the provider's page.
// ABOUTME: The catalogue names the box's cookie, and a session handed over without it is worded and offers the page again.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Account sign-in not remembered")
@MainActor
struct AccountSignInRememberTests {
    private static let login = "POST /api/providers/sciotte/login"
    private static let catalogue = "GET /api/providers/browser-signin"
    nonisolated private static let handOver = "POST /api/providers/browser-signin/garmin"

    /// A refusal in the API's envelope whose `details.reason` is `reason`.
    private static func refusal(_ reason: String) throws -> StubResponse {
        let body: [String: Any] = [
            "code": "InvalidInput", "message": "refused", "details": ["reason": reason],
            "timestamp": "2026-12-16T05:00:00Z",
        ]
        return StubResponse(status: 400, body: try JSONSerialization.data(withJSONObject: body))
    }

    /// A Garmin sign-in taken to its page and landed there, whose hand-over the server refuses
    /// for `reason`, or answers with `answer`.
    private func refusedHandOver(
        start: AccountSignInStart, reason: String = "sign_in_not_remembered", answer: StubResponse? = nil
    ) async throws -> AccountSignInModel {
        let harness = try AccountHarness(routes: [
            Self.login: try Self.refusal("sign_in_unavailable"),
            Self.catalogue: try .capture(200, .browserSignIn),
            Self.handOver: try answer ?? Self.refusal(reason),
        ])
        let model = AccountSignInModel(
            sources: DataSourcesModel(session: harness.session), target: .garmin, card: nil,
            consents: ConnectConsents(), start: start, clock: ImmediateClock())
        await model.begin()
        if start == .credentials {
            await model.signIn(AccountCredentials(identifier: "athlete@example.com", password: "secret-password"))
        }
        #expect(model.landed(at: try #require(URL(string: "https://connect.garmin.com/app/home"))))
        await model.handOver([])
        return model
    }

    private func failure(_ cause: AccountSignInFailure.Cause, page: Bool) -> AccountSignInPhase {
        .failed(AccountSignInFailure(cause: cause, offersProviderPage: page, authorization: nil))
    }

    @Test("a sign-in not remembered offers the page again, and its second landing is handed over")
    func offersThePageAgain() async throws {
        let model = try await refusedHandOver(start: .credentials)
        #expect(model.phase == failure(.notRemembered, page: true))
        await model.openProviderPage()
        guard case .providerPage = model.phase else {
            Issue.record("The page did not open again: \(model.phase)")
            return
        }
        #expect(model.landed(at: try #require(URL(string: "https://connect.garmin.com/app/home"))))
        #expect(model.phase == .handingOver)
    }

    @Test("a sign-in started on the page offers it again too, and no retry that would do the same")
    func pageStartOffersThePage() async throws {
        let model = try await refusedHandOver(start: .providerPage)
        #expect(model.phase == failure(.notRemembered, page: true))
        guard case .failed(let refused) = model.phase else {
            return
        }
        #expect(!refused.offersRetry)
        #expect(AccountSignInFailure(cause: .expired, offersProviderPage: true, authorization: nil).offersRetry)
    }

    @Test("a hand-over refused for another reason is not worded as one, nor offered the page again")
    func anotherReason() async throws {
        let model = try await refusedHandOver(start: .credentials, reason: "some_other_reason")
        #expect(model.phase == failure(.providerPageFailed, page: false))
    }

    @Test("the page opens again signed in only when the hand-over's answer was lost")
    func keepsTheBrowserOfALostAnswer() async throws {
        #expect(try await !refusedHandOver(start: .providerPage).keepsBrowser)
        // The provider turned the session down: the server's refusal names no reason.
        let turnedDown = try await refusedHandOver(start: .providerPage, answer: .status(400))
        #expect(turnedDown.phase == failure(.providerPageFailed, page: false))
        #expect(!turnedDown.keepsBrowser)

        let lost = try await refusedHandOver(start: .providerPage, answer: .status(504))
        #expect(lost.phase == failure(.providerPageFailed, page: false))
        #expect(lost.keepsBrowser)
        await lost.retry()
        #expect(lost.landed(at: try #require(URL(string: "https://connect.garmin.com/app/home"))))
        #expect(lost.keepsBrowser)
    }

    @Test("a retried hand-over the server turns down gives up the browser kept for it")
    func givesUpTheBrowserOnceAnswered() async throws {
        let landing = try #require(URL(string: "https://connect.garmin.com/app/home"))
        let catalogue = try StubResponse.capture(200, .browserSignIn)
        let turnedDown = StubResponse(status: 200, body: Data(#"{"status":"failed","error":"session rejected"}"#.utf8))
        let harness = try AccountHarness(
            transport: { DroppingTransport(base: $0, route: Self.handOver, dropped: [1], failure: .offline) },
            { $0.route == Self.handOver ? turnedDown : catalogue })
        let model = AccountSignInModel(
            sources: DataSourcesModel(session: harness.session), target: .garmin, card: nil,
            consents: ConnectConsents(), start: .providerPage, clock: ImmediateClock())
        await model.begin()
        #expect(model.landed(at: landing))
        await model.handOver([])
        #expect(model.keepsBrowser)

        await model.retry()
        #expect(model.landed(at: landing))
        await model.handOver([])
        #expect(model.phase == failure(.handOverRefused, page: false))
        #expect(!model.keepsBrowser)
    }

    @Test("the catalogue names the box's cookie for a provider that needs it, and for no other")
    func decodesTheCookie() throws {
        func entry(_ extra: String) throws -> BrowserSignIn {
            let json = #"{"provider":"garmin","login_url":"https://sso.garmin.com/","success_patterns":["/app"],"#
            return try WireCoding.makeDecoder().decode(
                BrowserSignIn.self, from: Data((json + #""cookie_domain":"garmin.com""# + extra + "}").utf8))
        }
        #expect(try entry(#","remember_cookie":"CASRMC""#).rememberCookie == "CASRMC")
        #expect(try entry("").rememberCookie == nil)
    }
}
