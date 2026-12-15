// ABOUTME: Tests the legal gate end to end over the session: blocking opens the gate, an acceptance leaves it, a stale one re-reads.
// ABOUTME: Also the notice period's prompt, which leaves the product open and comes back at the next session check once closed.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

/// The bodies of the legal tests, in the shapes dravr-platform serializes: `LegalStatus` and
/// `LegalRequirement` (`crates/pierre-core/src/models/legal_acceptance.rs`) on the captured
/// session's user, and the refusals `check_legal_acceptance` (`crates/pierre-services/src/
/// legal_acceptance.rs`) and the server's `403 LegalAcceptanceRequired` carry.
enum LegalBodies {
    static let current = "2026-12-01"
    static let stale = "2026-06-01"

    static func required(_ version: String = current) -> [String: Any] {
        [
            "terms_version": version, "privacy_version": version, "min_age": 16,
            "terms_url": "https://dravr.ai/terms", "privacy_url": "https://dravr.ai/privacy",
        ]
    }

    /// A `LegalStatus`; `blocking` and `ask_only` are written only when given.
    static func status(
        outstanding: Bool, blocking: Bool?, accepted: Bool, version: String = current, askOnly: Bool? = nil
    ) -> [String: Any] {
        var status: [String: Any] = [
            "required": required(version), "outstanding": outstanding,
            "accepted": accepted
                ? ["terms_version": stale, "privacy_version": stale, "accepted_at": "2026-06-09T14:03:22+00:00"]
                : NSNull(),
        ]
        if let blocking {
            status["blocking"] = blocking
        }
        if let askOnly {
            status["ask_only"] = askOnly
        }
        return status
    }

    /// The captured active session with `legal` on its user; none when `nil`.
    static func session(_ legal: [String: Any]?) throws -> StubResponse {
        var document = try #require(
            try JSONSerialization.jsonObject(with: Fixture.sessionActive.data()) as? [String: Any])
        var user = try #require(document["user"] as? [String: Any])
        user["legal"] = legal
        document["user"] = user
        return StubResponse(status: 200, body: try JSONSerialization.data(withJSONObject: document))
    }

    static func json(_ status: Int, _ object: [String: Any]) throws -> StubResponse {
        StubResponse(status: status, body: try JSONSerialization.data(withJSONObject: object))
    }

    /// The refusal of an acceptance naming versions other than the current ones.
    static func staleRefusal(_ version: String) throws -> StubResponse {
        try json(
            400,
            [
                "code": "InvalidInput", "message": "changed", "timestamp": "2026-12-08T17:15:02Z",
                "details": ["action": "accept_legal_terms", "required": required(version)],
            ])
    }

    /// The server's refusal of any call from an account that owes an acceptance.
    static func blockedRefusal() throws -> StubResponse {
        try json(
            403,
            [
                "code": "LegalAcceptanceRequired", "message": "accept", "timestamp": "2026-12-08T17:15:02Z",
                "details": ["action": "accept_legal_terms", "required": required()],
            ])
    }
}

/// A stub whose answers a test changes as the server's state moves.
final class LegalServer: Sendable {
    struct Answers {
        var session: StubResponse
        var accept: [StubResponse] = []
        var other: StubResponse = .status(200)
    }

    let answers: Mutex<Answers>

    init(session: StubResponse) {
        answers = Mutex(Answers(session: session))
    }

    func respond(_ request: RecordedRequest) -> StubResponse {
        answers.withLock { answers in
            switch request.route {
            case AccountHarness.sessionRoute: answers.session
            case "POST /api/user/legal-acceptance":
                if answers.accept.isEmpty {
                    .status(500)
                } else {
                    answers.accept.removeFirst()
                }
            default: answers.other
            }
        }
    }
}

@Suite("Legal gate")
@MainActor
struct LegalGateTests {
    private static let settled = LegalBodies.status(outstanding: false, blocking: false, accepted: true)

    private static func harness(_ legal: [String: Any]?) throws -> (AccountHarness, LegalServer) {
        let server = LegalServer(session: try LegalBodies.session(legal))
        let harness = try AccountHarness { server.respond($0) }
        return (harness, server)
    }

    private static func gate(_ harness: AccountHarness) async -> AccountGate {
        AccountGate(await harness.session.state)
    }

    private static func requirement(_ gate: AccountGate) -> LegalRequirement? {
        guard case .legal(_, let required) = gate else {
            return nil
        }
        return required
    }

    @Test("blocking opens the gate; ticking and accepting posts the shown versions and leaves it")
    func blockingThenAccepted() async throws {
        let (harness, server) = try Self.harness(LegalBodies.status(outstanding: true, blocking: true, accepted: false))
        await harness.session.restore()
        let required = try #require(Self.requirement(await Self.gate(harness)))
        #expect(required.termsVersion == LegalBodies.current)

        let model = LegalAcceptanceModel(session: harness.session, locale: "fr")
        #expect(!model.canAccept, "the button sends nothing until the box is ticked")
        await model.accept(required)
        #expect(harness.server.requests.filter { $0.path == "/api/user/legal-acceptance" }.isEmpty)

        let accepted = try LegalBodies.json(200, Self.settled)
        let settledSession = try LegalBodies.session(Self.settled)
        server.answers.withLock {
            $0.accept = [accepted]
            $0.session = settledSession
        }
        model.isAgreed = true
        await model.accept(required)
        let post = try #require(
            harness.server.requests.first { $0.path == "/api/user/legal-acceptance" }?.jsonBody)
        #expect(post["terms_version"] as? String == LegalBodies.current)
        #expect(post["privacy_version"] as? String == LegalBodies.current)
        #expect(post["age_16_plus"] as? Bool == true)
        #expect(post["surface"] as? String == "ios")
        #expect(post["locale"] as? String == "fr")
        #expect(model.outcome == .none)
        guard case .active = await Self.gate(harness) else {
            Issue.record("an accepted account stayed on the gate")
            return
        }
        #expect(
            harness.server.requests.filter { $0.path == "/api/auth/session" }.count == 2, "the session is read again")
    }

    @Test("an outstanding acceptance with no blocking field is the gate")
    func absentBlocking() async throws {
        let (harness, _) = try Self.harness(LegalBodies.status(outstanding: true, blocking: nil, accepted: false))
        await harness.session.restore()
        #expect(Self.requirement(await Self.gate(harness))?.privacyVersion == LegalBodies.current)
    }

    @Test("a notice period opens the product, with the prompt due")
    func noticePeriodIsUsable() async throws {
        let (harness, _) = try Self.harness(LegalBodies.status(outstanding: true, blocking: false, accepted: true))
        await harness.session.restore()
        guard case .active(let user) = await Self.gate(harness) else {
            Issue.record("a notice period closed the product")
            return
        }
        #expect(LegalNotice().due(for: user, check: 1)?.required.termsVersion == LegalBodies.current)
    }

    @Test("a 403 LegalAcceptanceRequired from an arbitrary call enters the gate and keeps the session")
    func refusalEntersGate() async throws {
        let (harness, server) = try Self.harness(nil)
        await harness.session.restore()
        let refusal = try LegalBodies.blockedRefusal()
        server.answers.withLock { $0.other = refusal }
        await #expect(throws: APIError.self) {
            _ = try await harness.session.send(APIRequest(.get, "/api/providers"))
        }
        let gate = await Self.gate(harness)
        #expect(Self.requirement(gate)?.termsVersion == LegalBodies.current)
        #expect(try harness.store.data(for: .refreshToken) == Data(AccountHarness.refreshToken.utf8))
        #expect(
            AccountError.api(.server(ServerError(status: 403, code: .legalAcceptanceRequired, message: "m"))).standing
                == .legalAcceptanceRequired(nil))
    }

    @Test("a stale version clears the box and reads the session again for the current versions")
    func staleVersionsReread() async throws {
        let (harness, server) = try Self.harness(
            LegalBodies.status(outstanding: true, blocking: true, accepted: false, version: LegalBodies.stale))
        await harness.session.restore()
        let shown = try #require(Self.requirement(await Self.gate(harness)))
        #expect(shown.termsVersion == LegalBodies.stale)
        let staleRefusal = try LegalBodies.staleRefusal(LegalBodies.current)
        let currentSession = try LegalBodies.session(
            LegalBodies.status(outstanding: true, blocking: true, accepted: false))
        server.answers.withLock {
            $0.accept = [staleRefusal]
            $0.session = currentSession
        }
        let model = LegalAcceptanceModel(session: harness.session, locale: nil)
        model.isAgreed = true
        await model.accept(shown)
        #expect(model.outcome == .versionsChanged)
        #expect(!model.isAgreed)
        #expect(Self.requirement(await Self.gate(harness))?.termsVersion == LegalBodies.current)
    }

    @Test("a stale refusal shows the versions it names even when the session read after it fails")
    func staleVersionsWithoutRead() async throws {
        let (harness, server) = try Self.harness(
            LegalBodies.status(outstanding: true, blocking: true, accepted: false, version: LegalBodies.stale))
        await harness.session.restore()
        let shown = try #require(Self.requirement(await Self.gate(harness)))
        let staleRefusal = try LegalBodies.staleRefusal(LegalBodies.current)
        server.answers.withLock {
            $0.accept = [staleRefusal]
            $0.session = .status(503)
        }
        let model = LegalAcceptanceModel(session: harness.session, locale: nil)
        model.isAgreed = true
        await model.accept(shown)
        #expect(model.outcome == .versionsChanged)
        #expect(Self.requirement(await Self.gate(harness))?.termsVersion == LegalBodies.current)
    }

    @Test("a failed acceptance stays on the gate with its error, and a retry succeeds")
    func failureThenRetry() async throws {
        let (harness, server) = try Self.harness(LegalBodies.status(outstanding: true, blocking: true, accepted: false))
        await harness.session.restore()
        let required = try #require(Self.requirement(await Self.gate(harness)))
        let model = LegalAcceptanceModel(session: harness.session, locale: nil)
        model.isAgreed = true
        await model.accept(required)
        guard case .failed = model.outcome else {
            Issue.record("a 500 was not kept as a failure: \(model.outcome)")
            return
        }
        #expect(model.isAgreed, "a failure keeps the box ticked for the retry")
        #expect(Self.requirement(await Self.gate(harness)) != nil)
        let accepted = try LegalBodies.json(200, Self.settled)
        let settledSession = try LegalBodies.session(Self.settled)
        server.answers.withLock {
            $0.accept = [accepted]
            $0.session = settledSession
        }
        await model.accept(required)
        #expect(model.outcome == .none)
        guard case .active = await Self.gate(harness) else {
            Issue.record("the retry did not leave the gate")
            return
        }
    }
}

@Suite("Legal notice")
struct LegalNoticeTests {
    private static func user(_ legal: [String: Any]?) throws -> UserInfo {
        let response = try LegalBodies.session(legal)
        let document = try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
        let user = try JSONSerialization.data(withJSONObject: try #require(document["user"]))
        return try WireCoding.makeDecoder().decode(UserInfo.self, from: user)
    }

    @Test("closed at one check, the prompt stays closed for it and comes back at the next")
    func dismissThenNextCheck() throws {
        let user = try Self.user(LegalBodies.status(outstanding: true, blocking: false, accepted: true))
        var notice = LegalNotice()
        #expect(notice.due(for: user, check: 1) != nil)
        notice.dismiss(at: 1)
        #expect(notice.due(for: user, check: 1) == nil)
        #expect(notice.due(for: user, check: 2)?.required.termsVersion == LegalBodies.current)
    }

    @Test("an existing account that is only asked gets the prompt, with the ask on the status it is due for")
    func askOnlyIsDue() throws {
        let user = try Self.user(LegalBodies.status(outstanding: true, blocking: false, accepted: false, askOnly: true))
        let due = try #require(LegalNotice().due(for: user, check: 1))
        #expect(due.isAskOnly)
        #expect(due.required.termsVersion == LegalBodies.current)
    }

    @Test("no prompt when nothing is owed, when it already refuses, or when the server sends no status")
    func notDue() throws {
        let notice = LegalNotice()
        for legal in [
            LegalBodies.status(outstanding: false, blocking: false, accepted: true),
            LegalBodies.status(outstanding: true, blocking: true, accepted: true),
            LegalBodies.status(outstanding: true, blocking: nil, accepted: true),
            nil,
        ] {
            #expect(notice.due(for: try Self.user(legal), check: 1) == nil)
        }
    }
}
