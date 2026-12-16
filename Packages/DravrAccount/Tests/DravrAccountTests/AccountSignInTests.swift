// ABOUTME: Tests an account sign-in in its order: the credential routes' bodies, the second factor, the provider page.
// ABOUTME: Each answer is the shape `crates/pierre-routes-auth/src/sciotte.rs` writes; the order is connect-plan.ts's.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

private enum SignInRoute {
    static let login = "POST /api/providers/sciotte/login"
    static let choice = "POST /api/providers/sciotte/select-2fa"
    static let code = "POST /api/providers/sciotte/submit-otp"
    static let cancel = "POST /api/providers/sciotte/cancel"
    static let catalogue = "GET /api/providers/browser-signin"
    static let handOver = "POST /api/providers/browser-signin/garmin"
    static let cards = "GET /api/providers"
}

/// The attempt id every test's sign-in names.
private let attempt = "attempt-0001"

/// A sign-in step's answer, as the server writes it.
private func answer(_ object: [String: Any]) throws -> StubResponse {
    StubResponse(status: 200, body: try JSONSerialization.data(withJSONObject: object))
}

/// A refusal in the API's envelope whose `details.reason` is `reason`.
private func refusal(_ reason: String) throws -> StubResponse {
    let body: [String: Any] = [
        "code": "InvalidInput", "message": "refused", "details": ["reason": reason],
        "timestamp": "2026-12-04T15:00:00Z",
    ]
    return StubResponse(status: 400, body: try JSONSerialization.data(withJSONObject: body))
}

/// The seeded athlete's card `key`: Garmin is not connected and its sign-in goes first with seats free.
private func athleteCard(_ key: String) throws -> ProviderCard {
    struct CardList: Decodable {
        let providers: [ProviderCard]
    }
    let list = try WireCoding.makeDecoder().decode(CardList.self, from: Fixture.providersAthlete.data())
    return try #require(list.providers.first { $0.provider == key })
}

/// Counts the polls a stub server answered, across the requests its handler serves.
private final class PollCount: Sendable {
    private let count = Mutex(0)

    /// Counts one more poll and returns how many there have been.
    func next() -> Int {
        count.withLock { count in
            count += 1
            return count
        }
    }
}

/// The sign-in a stub handler reaches while it answers, so a test can act during a request.
private final class SignInDuringRequest: Sendable {
    private let model = Mutex<AccountSignInModel?>(nil)

    /// The sign-in the handler acts on, set once it exists.
    func set(_ signIn: AccountSignInModel) {
        model.withLock { $0 = signIn }
    }

    /// Asks for another method while the request the handler answers is still in flight. The
    /// handler runs on the loading thread before it answers, so the main actor runs this ask
    /// before the answer that resumes the sign-in there.
    func useAnotherMethod() {
        guard let signIn = model.withLock({ $0 }) else {
            return
        }
        Task { @MainActor in signIn.useAnotherMethod() }
    }
}

@Suite("Account sign-in")
@MainActor
struct AccountSignInTests {
    private let credentials = AccountCredentials(identifier: "athlete@example.com", password: "secret-password")

    private func signIn(
        _ harness: AccountHarness, target: AccountSignInTarget = .garmin, card: String = "sciotte_garmin",
        consents: ConnectConsents = ConnectConsents(), clock: ImmediateClock = ImmediateClock()
    ) throws -> AccountSignInModel {
        AccountSignInModel(
            sources: DataSourcesModel(session: harness.session), target: target, card: try athleteCard(card),
            consents: consents, clock: clock, makeAttemptID: { attempt })
    }

    private func body(of route: String, in harness: AccountHarness) throws -> [String: Any] {
        try #require(harness.server.requests.first { $0.route == route }?.jsonBody)
    }

    private func failure(
        _ cause: AccountSignInFailure.Cause, page: Bool, authorization: AccountSignInTarget? = .garmin
    ) -> AccountSignInPhase {
        .failed(AccountSignInFailure(cause: cause, offersProviderPage: page, authorization: authorization))
    }

    @Test("the credentials go once under the server's field names, with the notice, the consents and the attempt")
    func credentialBody() async throws {
        let harness = try AccountHarness(routes: [SignInRoute.login: try answer(["status": "otp_required"])])
        let consents = ConnectConsents(noticeAccepted: true, offered: [.garminWorkoutTransfer, .garminAI])
        let model = try signIn(harness, consents: consents)
        await model.signIn(credentials)

        let sent = try body(of: SignInRoute.login, in: harness)
        #expect(sent["email"] as? String == "athlete@example.com")
        #expect(sent["password"] as? String == "secret-password")
        #expect(sent["method"] as? String == "email")
        #expect(sent["target"] as? String == "garmin")
        #expect(sent["tos_consent"] as? Bool == true)
        #expect(sent["consents"] as? [String] == ["garmin", "garmin_workout_transfer"])
        #expect(sent["attempt_id"] as? String == attempt)
        #expect(model.phase == .code(rejected: false))
        #expect(harness.server.routes == [SignInRoute.login])
        #expect(!String(describing: credentials).contains("secret-password"))
        #expect(!String(reflecting: credentials).contains("secret-password"))
    }

    @Test("empty credentials send nothing")
    func emptyCredentials() async throws {
        let harness = try AccountHarness(routes: [:])
        let model = try signIn(harness)
        await model.signIn(AccountCredentials(identifier: "  ", password: "secret-password"))
        await model.signIn(AccountCredentials(identifier: "athlete@example.com", password: ""))
        #expect(harness.server.routes.isEmpty)
        #expect(model.phase == .credentials)
    }

    @Test("a second-factor choice and a code name the attempt, and the connect reads the cards again")
    func secondFactorThenCode() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try answer([
                "status": "two_factor_choice", "options": [["id": "sms", "label": "Text message"]],
            ]),
            SignInRoute.choice: try answer(["status": "otp_required", "reason": "code_rejected"]),
            SignInRoute.code: try answer(["status": "connected", "provider": "sciotte_garmin"]),
            SignInRoute.cards: try .capture(200, .providersAthlete),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        let option = TwoFactorOption(id: "sms", label: "Text message")
        #expect(model.phase == .twoFactorChoice([option]))

        await model.choose(option)
        #expect(model.phase == .code(rejected: true))
        await model.submit(code: " 123456 ")
        #expect(model.phase == .connected)

        let choice = try body(of: SignInRoute.choice, in: harness)
        #expect(choice["option_id"] as? String == "sms")
        #expect(choice["attempt_id"] as? String == attempt)
        let code = try body(of: SignInRoute.code, in: harness)
        #expect(code["code"] as? String == "123456")
        #expect(code["attempt_id"] as? String == attempt)
        #expect(
            harness.server.routes == [SignInRoute.login, SignInRoute.choice, SignInRoute.code, SignInRoute.cards])
    }

    @Test(
        "a sign-in that could not complete, or met a challenge, opens the provider's page by itself",
        arguments: ["sign_in_unavailable", "login_challenge"])
    func movesOnToProviderPage(reason: String) async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try refusal(reason),
            SignInRoute.catalogue: try .capture(200, .browserSignIn),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        guard case .providerPage(let entry) = model.phase else {
            Issue.record("expected the provider's page, got \(model.phase)")
            return
        }
        #expect(entry.provider == "garmin")
        #expect(harness.server.routes == [SignInRoute.login, SignInRoute.catalogue])
    }

    @Test("a turned-down sign-in says the provider's words and offers its page, its authorization and a retry")
    func turnedDown() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try answer(["status": "failed", "error": "Invalid username or password"])
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.phase == failure(.turnedDown(reason: "Invalid username or password"), page: true))
        await model.retry()
        #expect(model.phase == .credentials)
    }

    @Test("a lapsed sign-in asks to start again, with the next steps beside it")
    func expired() async throws {
        let harness = try AccountHarness(routes: [SignInRoute.login: try refusal("login_flow_expired")])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.phase == failure(.expired, page: true))
    }

    @Test("a provider page that cannot open ends on the authorization, which the sheet hands to the screen")
    func providerPageFailsToAuthorization() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try refusal("sign_in_unavailable"),
            SignInRoute.catalogue: try answer(["providers": [Any](), "extension_store_urls": [String: String]()]),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.phase == failure(.providerPageFailed, page: false))
        model.continueWithAuthorization()
        #expect(model.phase == .authorize(.garmin))
    }

    @Test("once the provider's page was tried, a sign-in that cannot complete goes to the authorization by itself")
    func secondUnavailableAuthorizes() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try refusal("sign_in_unavailable"),
            SignInRoute.catalogue: try .capture(200, .browserSignIn),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        await model.retry()
        await model.signIn(credentials)
        #expect(model.phase == .authorize(.garmin))
    }

    @Test("TrainingPeaks has no authorization: its failures end on a retry")
    func noAuthorization() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try refusal("sign_in_unavailable"),
            SignInRoute.catalogue: try .capture(200, .browserSignIn),
        ])
        let model = try signIn(harness, target: .trainingpeaks, card: "sciotte_trainingpeaks")
        await model.signIn(credentials)
        #expect(model.phase == failure(.providerPageFailed, page: false, authorization: nil))
        await model.retry()
        await model.signIn(credentials)
        #expect(model.phase == failure(.unavailable, page: false, authorization: nil))
        model.continueWithAuthorization()
        #expect(model.phase == failure(.unavailable, page: false, authorization: nil))
    }

    @Test("closing a sign-in the provider still waits on cancels its attempt; a connected one sends nothing")
    func closeCancels() async throws {
        let waiting = try AccountHarness(routes: [
            SignInRoute.login: try answer(["status": "otp_required"]), SignInRoute.cancel: .status(200),
        ])
        let model = try signIn(waiting)
        await model.signIn(credentials)
        await model.close()
        #expect(waiting.server.routes == [SignInRoute.login, SignInRoute.cancel])
        #expect(try body(of: SignInRoute.cancel, in: waiting)["attempt_id"] as? String == attempt)

        let done = try AccountHarness(routes: [
            SignInRoute.login: try answer(["status": "connected", "provider": "sciotte_garmin"]),
            SignInRoute.cards: try .capture(200, .providersAthlete),
        ])
        let connected = try signIn(done)
        await connected.signIn(credentials)
        await connected.close()
        #expect(done.server.routes == [SignInRoute.login, SignInRoute.cards])
    }

    @Test("a number match polls at once, then every two seconds, until the sign-in moves on")
    func numberMatchPolls() async throws {
        let polls = PollCount()
        let numberMatch = try answer(["status": "number_match", "number": "42"])
        let connected = try answer(["status": "connected", "provider": "sciotte_garmin"])
        let cards = try StubResponse.capture(200, .providersAthlete)
        let harness = try AccountHarness { request in
            switch request.route {
            case SignInRoute.login: return numberMatch
            case SignInRoute.choice: return polls.next() < 2 ? numberMatch : connected
            case SignInRoute.cards: return cards
            default: return .status(404)
            }
        }
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        #expect(model.phase == .numberMatch("42"))
        await model.followNumberMatch()
        #expect(model.phase == .connected)
        let options = harness.server.requests.filter { $0.route == SignInRoute.choice }.map {
            $0.jsonBody?["option_id"] as? String
        }
        #expect(options == ["poll", "poll"])
        #expect(clock.waits == [.seconds(2)])
    }

    @Test("another method is sent in a poll's place and leaves the number for the provider's chooser")
    func anotherMethod() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try answer(["status": "number_match", "number": "42"]),
            SignInRoute.choice: try answer(["status": "two_factor_choice", "options": [["id": "sms", "label": "SMS"]]]),
        ])
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        model.useAnotherMethod()
        #expect(model.anotherMethodAsked)
        await model.followNumberMatch()
        #expect(model.phase == .twoFactorChoice([TwoFactorOption(id: "sms", label: "SMS")]))
        #expect(try body(of: SignInRoute.choice, in: harness)["option_id"] as? String == "another_way")
        #expect(clock.waits.isEmpty)
    }

    @Test("another method asked during a poll that shows the number again is sent at once")
    func anotherMethodDuringPoll() async throws {
        let during = SignInDuringRequest()
        let polls = PollCount()
        let numberMatch = try answer(["status": "number_match", "number": "42"])
        let chooser = try answer(["status": "two_factor_choice", "options": [["id": "sms", "label": "SMS"]]])
        let harness = try AccountHarness { request in
            switch request.route {
            case SignInRoute.login: return numberMatch
            case SignInRoute.choice:
                guard polls.next() == 1 else {
                    return chooser
                }
                during.useAnotherMethod()
                return numberMatch
            default: return .status(404)
            }
        }
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        during.set(model)
        await model.signIn(credentials)
        await model.followNumberMatch()
        #expect(model.phase == .twoFactorChoice([TwoFactorOption(id: "sms", label: "SMS")]))
        let options = harness.server.requests.filter { $0.route == SignInRoute.choice }.map {
            $0.jsonBody?["option_id"] as? String
        }
        #expect(options == ["poll", "another_way"])
        #expect(clock.waits.isEmpty)
    }

    @Test("another method asked during a poll that moves the sign-in on is forgotten")
    func anotherMethodOutlivedByPoll() async throws {
        let during = SignInDuringRequest()
        let polls = PollCount()
        let numberMatch = try answer(["status": "number_match", "number": "42"])
        let chooser = try answer(["status": "two_factor_choice", "options": [["id": "app", "label": "App"]]])
        let connected = try answer(["status": "connected", "provider": "sciotte_garmin"])
        let cards = try StubResponse.capture(200, .providersAthlete)
        let harness = try AccountHarness { request in
            switch request.route {
            case SignInRoute.login: return numberMatch
            case SignInRoute.choice:
                switch polls.next() {
                case 1:
                    // The person asks for another method as the provider moves on by itself.
                    during.useAnotherMethod()
                    return chooser
                case 2: return numberMatch
                default: return connected
                }
            case SignInRoute.cards: return cards
            default: return .status(404)
            }
        }
        let model = try signIn(harness)
        during.set(model)
        await model.signIn(credentials)
        await model.followNumberMatch()
        #expect(model.phase == .twoFactorChoice([TwoFactorOption(id: "app", label: "App")]))
        #expect(!model.anotherMethodAsked)
        await model.choose(TwoFactorOption(id: "app", label: "App"))
        #expect(model.phase == .numberMatch("42"))
        await model.followNumberMatch()
        #expect(model.phase == .connected)
        let options = harness.server.requests.filter { $0.route == SignInRoute.choice }.map {
            $0.jsonBody?["option_id"] as? String
        }
        #expect(options == ["poll", "app", "poll"])
    }

    @Test("a number match with no number to tap waits for an approval")
    func placeholderNumber() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try answer(["status": "number_match", "number": "Check your phone"])
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.phase == .numberMatch(nil))
    }

    @Test("the provider's page landing hands its session over once and connects")
    func handOver() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try refusal("sign_in_unavailable"),
            SignInRoute.catalogue: try .capture(200, .browserSignIn),
            SignInRoute.handOver: try answer(["status": "connected", "provider": "sciotte_garmin"]),
            SignInRoute.cards: try .capture(200, .providersAthlete),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        let landing = try #require(URL(string: "https://connect.garmin.com/modern/"))
        #expect(!model.landed(at: try #require(URL(string: "https://sso.garmin.com/portal/sso/en-US/sign-in"))))
        #expect(model.landed(at: landing))
        #expect(model.phase == .handingOver)
        #expect(!model.landed(at: landing))
        let cookie = try #require(
            HTTPCookie(properties: [.name: "SESSIONID", .value: "v", .domain: ".garmin.com", .path: "/"]))
        let other = try #require(
            HTTPCookie(properties: [.name: "tracker", .value: "t", .domain: ".example.com", .path: "/"]))
        await model.handOver([cookie, other])
        #expect(model.phase == .connected)
        let sent = try #require(try body(of: SignInRoute.handOver, in: harness)["cookies"] as? [[String: Any]])
        #expect(sent.map { $0["name"] as? String } == ["SESSIONID"])
    }

    @Test("a session the provider's page opened that the server turns down offers the authorization")
    func handOverTurnedDown() async throws {
        let harness = try AccountHarness(routes: [
            SignInRoute.login: try refusal("sign_in_unavailable"),
            SignInRoute.catalogue: try .capture(200, .browserSignIn),
            SignInRoute.handOver: try answer(["status": "failed", "error": "session rejected"]),
        ])
        let model = try signIn(harness)
        await model.signIn(credentials)
        #expect(model.landed(at: try #require(URL(string: "https://connect.garmin.com/app/home"))))
        await model.handOver([])
        #expect(model.phase == failure(.handOverRefused, page: false))
        #expect(!model.keepsBrowser)
    }
}
