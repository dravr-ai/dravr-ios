// ABOUTME: Tests a phone wait whose answer was lost: the number or the approval stays, the sign-in looks again.
// ABOUTME: Answers are the shapes dravr-platform's sciotte routes write, the 409 its step hold (`sciotte_step_hold.rs`).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

private enum Route {
    static let login = "POST /api/providers/sciotte/login"
    static let choice = "POST /api/providers/sciotte/select-2fa"
    static let code = "POST /api/providers/sciotte/submit-otp"
    static let cancel = "POST /api/providers/sciotte/cancel"
    static let cards = "GET /api/providers"
}

private let attempt = "attempt-0003"

private func answer(_ object: [String: Any]) throws -> StubResponse {
    StubResponse(status: 200, body: try JSONSerialization.data(withJSONObject: object))
}

private func refusal(_ reason: String, status: Int, code: String = "InvalidInput") throws -> StubResponse {
    let body: [String: Any] = ["code": code, "message": "refused", "details": ["reason": reason]]
    return StubResponse(status: status, body: try JSONSerialization.data(withJSONObject: body))
}

/// The 409 a step gets while another runs on the same sign-in, as `sciotte_step_hold.rs` writes it.
private func stepInProgress() throws -> StubResponse {
    try refusal("sign_in_step_in_progress", status: 409, code: "ResourceLocked")
}

/// Answers each request to the choice route from `choices` in turn, the last one for every later
/// request, and the login with `login`.
private final class ScriptedSignIn: Sendable {
    private let login: StubResponse
    private let choices: [StubResponse]
    private let sent = Mutex(0)
    private let cards: StubResponse
    /// Runs as the choice whose arrival, counted from 1, is its key is answered.
    private let during: [Int: @Sendable () -> Void]

    init(login: StubResponse, choices: [StubResponse], during: [Int: @Sendable () -> Void] = [:]) throws {
        self.login = login
        self.choices = choices
        self.during = during
        self.cards = try .capture(200, .providersAthlete)
    }

    func answer(_ request: RecordedRequest) -> StubResponse {
        switch request.route {
        case Route.login: return login
        case Route.cards: return cards
        case Route.cancel: return .status(200)
        case Route.choice:
            let arrival = sent.withLock {
                $0 += 1
                return $0
            }
            during[arrival]?()
            return choices[min(arrival, choices.count) - 1]
        default: return .status(404)
        }
    }
}

/// The sign-in a stub handler reaches while it answers, so a test can bring the app back to the
/// foreground during a request. The handler runs before the answer reaches the sign-in, so the
/// main actor runs the return first.
private final class ReturnDuringRequest: Sendable {
    private let model = Mutex<AccountSignInModel?>(nil)

    func set(_ signIn: AccountSignInModel) {
        model.withLock { $0 = signIn }
    }

    func returnToForeground() {
        guard let signIn = model.withLock({ $0 }) else {
            return
        }
        Task { @MainActor in signIn.returnedToForeground() }
    }
}

@Suite("Account sign-in: a phone wait whose answer was lost")
@MainActor
struct AccountSignInResumeTests {
    private let credentials = AccountCredentials(identifier: "athlete@example.com", password: "secret-password")
    private let app = TwoFactorOption(id: "app", label: "Approve on your phone")

    private func makeHarness(
        _ script: ScriptedSignIn, dropping dropped: Set<Int> = [], as failure: TransportError = .offline
    )
        throws -> AccountHarness
    {
        try AccountHarness(
            transport: { DroppingTransport(base: $0, route: Route.choice, dropped: dropped, failure: failure) },
            script.answer)
    }

    private func signIn(_ harness: AccountHarness, clock: any Clock<Duration>) throws -> AccountSignInModel {
        struct CardList: Decodable {
            let providers: [ProviderCard]
        }
        let cards = try WireCoding.makeDecoder().decode(CardList.self, from: Fixture.providersAthlete.data())
        let card = try #require(cards.providers.first { $0.provider == "sciotte_garmin" })
        return AccountSignInModel(
            sources: DataSourcesModel(session: harness.session), target: .garmin, card: card,
            consents: ConnectConsents(), clock: clock, makeAttemptID: { attempt })
    }

    private func options(_ harness: AccountHarness) -> [String?] {
        harness.server.requests.filter { $0.route == Route.choice }.map { $0.jsonBody?["option_id"] as? String }
    }

    private func numberMatch() throws -> StubResponse {
        try answer(["status": "number_match", "number": "42"])
    }

    private func connected() throws -> StubResponse {
        try answer(["status": "connected", "provider": "sciotte_garmin"])
    }

    private func chooser() throws -> StubResponse {
        try answer(["status": "two_factor_choice", "options": [["id": "app", "label": "Approve on your phone"]]])
    }

    @Test(
        "a poll whose answer the phone dropped keeps the number, sends no cancel, and a return looks at once",
        .timeLimit(.minutes(1)))
    func pollLossKeepsNumber() async throws {
        let script = try ScriptedSignIn(login: try numberMatch(), choices: [try numberMatch(), try connected()])
        let harness = try makeHarness(script, dropping: [1], as: .timedOut)
        let clock = ParkedClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        let follow = Task { await model.followNumberMatch() }
        var parked = clock.parked.makeAsyncIterator()
        await parked.next()
        #expect(model.phase == .numberMatch("42"))
        #expect(harness.server.routes == [Route.login, Route.choice])

        model.returnedToForeground()
        await follow.value
        #expect(model.phase == .connected)
        #expect(options(harness) == ["poll", "poll"])
        #expect(!harness.server.routes.contains(Route.cancel))
    }

    @Test(
        "a return while the held approval was on its way looks at once after its answer is lost",
        .timeLimit(.minutes(1)))
    func returnDuringLostApproval() async throws {
        let during = ReturnDuringRequest()
        let script = try ScriptedSignIn(
            login: try chooser(), choices: [try connected(), try connected()],
            during: [1: { during.returnToForeground() }])
        let harness = try makeHarness(script, dropping: [1])
        let model = try signIn(harness, clock: ParkedClock())
        during.set(model)
        await model.signIn(credentials)
        await model.choose(app)
        #expect(model.phase == .connected)
        #expect(options(harness) == ["app", "poll"])
    }

    @Test("a return during a poll that answered leaves the next pause as it is")
    func returnDuringAnsweredPoll() async throws {
        let during = ReturnDuringRequest()
        let script = try ScriptedSignIn(
            login: try numberMatch(), choices: [try numberMatch(), try connected()],
            during: [1: { during.returnToForeground() }])
        let harness = try makeHarness(script)
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        during.set(model)
        await model.signIn(credentials)
        await model.followNumberMatch()
        #expect(model.phase == .connected)
        #expect(options(harness) == ["poll", "poll"])
        #expect(clock.waits == [.seconds(2)])
    }

    @Test(
        "a poll the server or a gateway answered with a lost answer is sent again two seconds later",
        arguments: [
            "409 sign_in_step_in_progress", "502", "504",
        ])
    func lostAnswersPollAgain(lost: String) async throws {
        let first: StubResponse =
            switch lost {
            case "502": .status(502)
            case "504": .status(504)
            default: try stepInProgress()
            }
        let script = try ScriptedSignIn(login: try numberMatch(), choices: [first, try connected()])
        let harness = try makeHarness(script)
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        await model.followNumberMatch()
        #expect(model.phase == .connected)
        #expect(options(harness) == ["poll", "poll"])
        #expect(clock.waits == [.seconds(2)])
        #expect(!harness.server.routes.contains(Route.cancel))
    }

    @Test("an approval whose held answer was lost stays on screen, sends no cancel, and the poll's answer connects")
    func approvalLossPolls() async throws {
        let script = try ScriptedSignIn(
            login: try chooser(), choices: [try connected(), try stepInProgress(), try connected()])
        let harness = try makeHarness(script, dropping: [1], as: .timedOut)
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        await model.choose(app)
        #expect(model.phase == .connected)
        #expect(options(harness) == ["app", "poll", "poll"])
        #expect(clock.waits == [.seconds(2), .seconds(2)])
        #expect(harness.server.routes.filter { $0 == Route.cancel }.isEmpty)
    }

    @Test("an approval that lost its answer while a number showed follows the number match from its poll")
    func approvalLossFindsNumber() async throws {
        let script = try ScriptedSignIn(
            login: try chooser(), choices: [try numberMatch(), try numberMatch(), try connected()])
        let harness = try makeHarness(script, dropping: [1])
        let clock = ImmediateClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        await model.choose(app)
        #expect(model.phase == .numberMatch("42"))
        await model.followNumberMatch()
        #expect(model.phase == .connected)
        #expect(options(harness) == ["app", "poll", "poll"])
    }

    @Test(
        "a lapsed or cancelled sign-in still ends a phone wait, from the poll and from the approval",
        arguments: [("login_flow_expired", 400), ("login_cancelled", 409)])
    func refusalsStillEnd(reason: String, status: Int) async throws {
        let ending = try refusal(reason, status: status)
        let polled = try makeHarness(try ScriptedSignIn(login: try numberMatch(), choices: [ending]))
        let polling = try signIn(polled, clock: ImmediateClock())
        await polling.signIn(credentials)
        await polling.followNumberMatch()

        let approved = try makeHarness(try ScriptedSignIn(login: try chooser(), choices: [ending]))
        let approving = try signIn(approved, clock: ImmediateClock())
        await approving.signIn(credentials)
        await approving.choose(app)

        for (model, harness) in [(polling, polled), (approving, approved)] {
            guard case .failed(let failure) = model.phase else {
                Issue.record("expected the sign-in to end, got \(model.phase)")
                continue
            }
            if reason == "login_flow_expired" {
                #expect(failure.cause == .expired)
            } else if case .refused(let error, .verification) = failure.cause {
                #expect(error.apiError?.status == 409)
            } else {
                Issue.record("expected the cancel's refusal, got \(failure.cause)")
            }
            #expect(options(harness).count == 1)
        }
    }

    @Test("a loss six minutes after the first ends the sign-in as before, cancel included")
    func lossPastWindowEnds() async throws {
        let clock = ImmediateClock()
        let script = try ScriptedSignIn(
            login: try numberMatch(), choices: [try numberMatch()],
            during: [2: { clock.advance(by: .seconds(360)) }])
        let harness = try makeHarness(script, dropping: [1, 2], as: .timedOut)
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        await model.followNumberMatch()
        #expect(
            model.phase
                == .failed(
                    AccountSignInFailure(
                        cause: .refused(.api(.transport(.timedOut)), during: .verification),
                        offersProviderPage: true, authorization: .garmin)))
        #expect(options(harness) == ["poll", "poll"])
        #expect(harness.server.routes.last == Route.cancel)
    }

    @Test("an answered poll starts the window over: a later loss is looked for again")
    func answerResetsWindow() async throws {
        let clock = ImmediateClock()
        let script = try ScriptedSignIn(
            login: try numberMatch(),
            choices: [try numberMatch(), try numberMatch(), try numberMatch(), try connected()],
            during: [2: { clock.advance(by: .seconds(360)) }])
        let harness = try makeHarness(script, dropping: [1, 3])
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        await model.followNumberMatch()
        #expect(model.phase == .connected)
        #expect(options(harness) == ["poll", "poll", "poll", "poll"])
    }

    @Test(
        "closing the sheet while an approval looks again stops the looks and cancels the attempt",
        .timeLimit(.minutes(1)))
    func closeStopsLooking() async throws {
        let script = try ScriptedSignIn(login: try chooser(), choices: [try connected()])
        let harness = try makeHarness(script, dropping: [1])
        let clock = ParkedClock()
        let model = try signIn(harness, clock: clock)
        await model.signIn(credentials)
        let choice = Task { await model.choose(app) }
        var parked = clock.parked.makeAsyncIterator()
        await parked.next()
        #expect(model.phase == .approval)

        await model.close()
        await choice.value
        model.returnedToForeground()
        #expect(model.phase == .approval)
        #expect(options(harness) == ["app"])
        #expect(harness.server.routes.last == Route.cancel)
    }

    @Test("a step that does not wait on the phone fails on a lost answer as before")
    func otherStepsUnchanged() async throws {
        let codeHarness = try AccountHarness(
            transport: { DroppingTransport(base: $0, route: Route.code, dropped: [1], failure: .offline) },
            try ScriptedSignIn(login: try answer(["status": "otp_required"]), choices: []).answer)
        let code = try signIn(codeHarness, clock: ImmediateClock())
        await code.signIn(credentials)
        await code.submit(code: "123456")
        #expect(
            code.phase
                == .failed(
                    AccountSignInFailure(
                        cause: .refused(.api(.transport(.offline)), during: .code), offersProviderPage: true,
                        authorization: .garmin)))

        let sms = TwoFactorOption(id: "sms", label: "Text message")
        let smsHarness = try makeHarness(
            try ScriptedSignIn(
                login: try answer(["status": "two_factor_choice", "options": [["id": "sms", "label": "SMS"]]]),
                choices: [try stepInProgress()]))
        let choice = try signIn(smsHarness, clock: ImmediateClock())
        await choice.signIn(credentials)
        await choice.choose(sms)
        guard case .failed(let failure) = choice.phase, case .refused(let error, .verification) = failure.cause else {
            Issue.record("expected the refusal, got \(choice.phase)")
            return
        }
        #expect(error.apiError?.status == 409)
        #expect(options(smsHarness) == ["sms"])
    }
}
