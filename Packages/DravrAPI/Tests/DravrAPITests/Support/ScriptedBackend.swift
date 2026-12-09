// ABOUTME: A scripted stand-in for the server's auth routes: token rotation, session restore, logout.
// ABOUTME: Rotates refresh tokens the way the server does, and lets a test force any refusal at any step.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization

/// The server side of a session test.
///
/// A test double, kept in the test target. It exists because the conditions under test cannot be
/// produced on demand against a real server: an access token that lapses at a chosen request, a
/// refresh token refused as replayed, a suspended account, a 5xx during refresh, a 429. It
/// follows the server's rules (`crates/pierre-services/src/auth.rs`, `refresh_session`): a
/// refresh token exchanges once and names its successor, a presented token that is not the
/// current one is `400 invalid_grant`, and an access token that is not current is `401
/// AuthInvalid`. The live suite runs the same client code against the real routes.
final class ScriptedBackend: Sendable {
    struct State: Sendable {
        var generation = 1
        var user = UserInfoFixture.active
        /// Answers for the next code exchanges, first in first out; empty means "issue tokens".
        var codeAnswers: [StubResponse] = []
        /// Answers for the next refreshes, first in first out; empty means "rotate".
        var refreshAnswers: [StubResponse] = []
        /// Answers for the next session reads; empty means "answer from the bearer".
        var sessionAnswers: [StubResponse] = []
        /// Answers for the next logouts; empty means "200".
        var logoutAnswers: [StubResponse] = []
        /// Answers for the next requests to any other path; empty means "answer from the bearer".
        var apiAnswers: [StubResponse] = []
        /// Whether the access token just issued is refused too.
        var refusesEveryAccessToken = false
    }

    static let invalidGrant = StubResponse.json(
        400, #"{"error":"invalid_grant","error_description":"Invalid or expired refresh token"}"#)
    static let unauthorized = StubResponse.json(
        401, #"{"code":"AuthInvalid","message":"JWT validation failed","timestamp":"2026-11-27T17:15:02Z"}"#)

    private let state = Mutex(State())

    /// Changes the script.
    func update(_ change: @Sendable (inout State) -> Void) {
        state.withLock { change(&$0) }
    }

    var generation: Int {
        state.withLock { $0.generation }
    }

    var accessToken: String { "access-\(generation)" }
    var refreshToken: String { "refresh-\(generation)" }

    static func apiError(_ status: Int, _ code: String, headers: [String: String] = [:]) -> StubResponse {
        .json(
            status, #"{"code":"\#(code)","message":"m","timestamp":"2026-11-27T17:15:02Z"}"#, headers: headers)
    }

    static func oauthError(_ status: Int, _ code: String, reason: String? = nil) -> StubResponse {
        guard let reason else {
            return .json(status, #"{"error":"\#(code)","error_description":"d"}"#)
        }
        return .json(status, #"{"error":"\#(code)","error_description":"d","reason":"\#(reason)"}"#)
    }

    /// The handler to give a `StubServer`.
    func respond(to request: RecordedRequest) -> StubResponse {
        state.withLock { state in
            switch (request.method, request.path) {
            case ("POST", "/oauth/token"):
                Self.token(request, &state)
            case ("GET", "/api/auth/session"):
                Self.next(&state.sessionAnswers) ?? Self.session(request, state)
            case ("POST", "/api/auth/logout"):
                Self.next(&state.logoutAnswers) ?? .json(200, #"{"message":"Logged out successfully"}"#)
            default:
                Self.next(&state.apiAnswers) ?? Self.api(request, state)
            }
        }
    }

    private static func next(_ answers: inout [StubResponse]) -> StubResponse? {
        answers.isEmpty ? nil : answers.removeFirst()
    }

    private static func accepts(_ request: RecordedRequest, _ state: State) -> Bool {
        !state.refusesEveryAccessToken && request.bearer == "access-\(state.generation)"
    }

    private static func token(_ request: RecordedRequest, _ state: inout State) -> StubResponse {
        let form = request.form
        if form["grant_type"] == "authorization_code" {
            return next(&state.codeAnswers) ?? tokens(state)
        }
        if let scripted = next(&state.refreshAnswers) {
            return scripted
        }
        guard form["refresh_token"] == "refresh-\(state.generation)" else {
            return invalidGrant
        }
        state.generation += 1
        return tokens(state)
    }

    private static func tokens(_ state: State) -> StubResponse {
        .json(
            200,
            """
            {"access_token":"access-\(state.generation)","token_type":"Bearer","expires_in":86399,
             "refresh_token":"refresh-\(state.generation)","scope":"offline_access","user":\(state.user),
             "csrf_token":"csrf"}
            """,
            headers: ["Set-Cookie": "auth_token=cookie-jwt; Path=/; HttpOnly"])
    }

    private static func session(_ request: RecordedRequest, _ state: State) -> StubResponse {
        guard accepts(request, state) else {
            return unauthorized
        }
        return .json(
            200, #"{"user":\#(state.user),"access_token":"access-\#(state.generation)","csrf_token":"csrf"}"#)
    }

    private static func api(_ request: RecordedRequest, _ state: State) -> StubResponse {
        accepts(request, state) ? .json(200, #"{"ok":true}"#) : unauthorized
    }
}

/// Everything a session test needs: the scripted server, the stores and the session under test.
struct SessionHarness {
    let backend = ScriptedBackend()
    let server: StubServer
    let store = InMemorySecureStore()
    let attest: ScriptedAppAttest
    let client: APIClient
    let session: SessionManager

    /// Creates a harness.
    ///
    /// - Parameters:
    ///   - signedIn: whether the store starts with the session the backend currently accepts.
    ///   - attest: the attestation script; unsupported by default, as on the Simulator.
    ///   - transport: wraps the live transport when a test needs to hold a request.
    /// - Throws: when the stub server's configuration or the seeded store is refused.
    init(
        signedIn: Bool = true,
        attest: ScriptedAppAttest.Script = ScriptedAppAttest.Script(isSupported: false),
        transport: ((URLSessionTransport) -> any HTTPTransport)? = nil
    ) throws {
        let backend = backend
        server = StubServer { backend.respond(to: $0) }
        self.attest = ScriptedAppAttest(attest)
        if signedIn {
            try store.set(Data(backend.accessToken.utf8), for: .accessToken)
            try store.set(Data(backend.refreshToken.utf8), for: .refreshToken)
            try store.set(Data(UserInfoFixture.active.utf8), for: .user)
        }
        client = try server.client(transport: transport?(server.transport))
        session = SessionManager(
            client: client, store: store, evidence: DeviceEvidenceProvider(service: self.attest, store: store))
    }

    /// The requests the token endpoint received with `grant`.
    func tokenRequests(grant: String) -> [RecordedRequest] {
        server.requests(to: "/oauth/token").filter { $0.form["grant_type"] == grant }
    }
}

/// The path every session test calls as "some authenticated route".
let anyRoute = APIRequest(.get, "/api/chat/conversations")
