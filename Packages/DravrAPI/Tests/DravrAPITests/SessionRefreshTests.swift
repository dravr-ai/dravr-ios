// ABOUTME: Tests for the 401 path: single-flight refresh, one retry, and exactly which answers end a session.
// ABOUTME: Proves a 403, a 429, a 5xx and a network failure never sign anyone out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Refresh on 401")
struct SessionRefreshTests {
    /// A harness whose stored access token the server no longer accepts.
    private func lapsed(transport: ((URLSessionTransport) -> any HTTPTransport)? = nil) throws -> SessionHarness {
        let harness = try SessionHarness(transport: transport)
        try harness.store.set(Data("access-lapsed".utf8), for: .accessToken)
        return harness
    }

    @Test("a 401 refreshes once, stores both successors, and retries once with the new token")
    func refreshesAndRetries() async throws {
        let harness = try lapsed()
        let response = try await harness.session.send(anyRoute)

        #expect(response.status == 200)
        #expect(harness.server.requests(to: anyRoute.path).map(\.bearer) == ["access-lapsed", "access-2"])
        let refresh = try #require(harness.tokenRequests(grant: "refresh_token").first)
        #expect(refresh.form == ["grant_type": "refresh_token", "refresh_token": "refresh-1"])
        #expect(refresh.header("Authorization") == nil)
        #expect(refresh.header("Content-Type") == "application/x-www-form-urlencoded")
        #expect(harness.tokenRequests(grant: "refresh_token").count == 1)
        #expect(harness.store.string(for: .accessToken) == "access-2")
        #expect(harness.store.string(for: .refreshToken) == "refresh-2")
        #expect(await harness.session.state.user != nil)
    }

    @Test("the successor refresh token is stored before the access token")
    func storesRefreshTokenFirst() async throws {
        let harness = try lapsed()
        let before = harness.store.writes.count
        _ = try await harness.session.send(anyRoute)
        #expect(Array(harness.store.writes.dropFirst(before)) == [.refreshToken, .accessToken, .user])
    }

    @Test("requests that fail together share one refresh")
    func singleFlight() async throws {
        let gate = Gate()
        let harness = try lapsed { GatedTransport(base: $0, gate: gate, heldPath: "/oauth/token") }
        let callers = 6

        let statuses = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<callers {
                group.addTask { try await harness.session.send(anyRoute).status }
            }
            // Every caller has been refused and exactly one refresh is waiting at the gate.
            try await eventually {
                harness.server.requests(to: anyRoute.path).count == callers
            }
            try await eventually { await gate.arrivals == 1 }
            await gate.open()
            var statuses: [Int] = []
            for try await status in group {
                statuses.append(status)
            }
            return statuses
        }

        #expect(statuses == Array(repeating: 200, count: callers))
        #expect(await gate.arrivals == 1)
        #expect(harness.tokenRequests(grant: "refresh_token").count == 1)
        let bearers = harness.server.requests(to: anyRoute.path).compactMap(\.bearer)
        #expect(bearers.filter { $0 == "access-lapsed" }.count == callers)
        #expect(bearers.filter { $0 == "access-2" }.count == callers)
        #expect(harness.store.string(for: .refreshToken) == "refresh-2")
    }

    @Test("a request refused with a token that was already replaced retries without another refresh")
    func staleTokenAfterRefresh() async throws {
        // The first request to the route is held before it is sent, with the lapsed token
        // already in hand; every later request passes.
        let gate = Gate(holdsOnlyFirst: true)
        let harness = try lapsed { GatedTransport(base: $0, gate: gate, heldPath: anyRoute.path) }

        async let held = harness.session.send(anyRoute).status
        try await eventually { await gate.arrivals == 1 }
        // Meanwhile another request is refused, renews the session and succeeds.
        #expect(try await harness.session.send(anyRoute).status == 200)
        await gate.open()
        #expect(try await held == 200)

        #expect(harness.tokenRequests(grant: "refresh_token").count == 1)
        #expect(
            harness.server.requests(to: anyRoute.path).map(\.bearer)
                == ["access-lapsed", "access-2", "access-lapsed", "access-2"])
    }

    @Test("a refused refresh (400 invalid_grant) signs out and empties the store")
    func invalidGrant() async throws {
        let harness = try lapsed()
        try harness.store.set(Data("refresh-replayed".utf8), for: .refreshToken)
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(await harness.session.state == .signedOut(.sessionExpired))
        #expect(harness.store.string(for: .accessToken) == nil)
        #expect(harness.store.string(for: .refreshToken) == nil)
        #expect(harness.store.string(for: .user) == nil)
        #expect(harness.server.requests(to: anyRoute.path).count == 1)
    }

    @Test("a refresh refused for a suspended account (400 access_denied) signs out and says why")
    func suspendedOnRefresh() async throws {
        let harness = try lapsed()
        harness.backend.update { $0.refreshAnswers = [ScriptedBackend.oauthError(400, "access_denied")] }
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(await harness.session.state == .signedOut(.accountSuspended))
    }

    @Test("a 401 with no refresh token stored signs out without calling the token endpoint")
    func noRefreshToken() async throws {
        let harness = try lapsed()
        try harness.store.remove(.refreshToken)
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(await harness.session.state == .signedOut(.sessionExpired))
        #expect(harness.server.requests(to: "/oauth/token").isEmpty)
    }

    @Test("a second 401 after a successful refresh signs out instead of looping")
    func refusedAgain() async throws {
        let harness = try lapsed()
        harness.backend.update { $0.refusesEveryAccessToken = true }
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(await harness.session.state == .signedOut(.sessionExpired))
        #expect(harness.server.requests(to: anyRoute.path).count == 2)
        #expect(harness.tokenRequests(grant: "refresh_token").count == 1)
    }

    @Test(
        "a refresh that fails on the server's side keeps the session and reports the failure",
        arguments: [
            ScriptedBackend.oauthError(500, "server_error"), ScriptedBackend.apiError(500, "DatabaseError"),
            ScriptedBackend.apiError(503, "ResourceUnavailable", headers: ["Retry-After": "9"]),
            StubResponse.json(502, "bad gateway"), ScriptedBackend.oauthError(400, "invalid_request"),
        ])
    func refreshServerFault(answer: StubResponse) async throws {
        let harness = try lapsed()
        harness.backend.update { $0.refreshAnswers = [answer] }
        do {
            _ = try await harness.session.send(anyRoute)
            Issue.record("the call must fail")
        } catch {
            #expect(error != .signedOut)
            #expect(error.status != nil)
        }
        #expect(await harness.session.state.user != nil)
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        // The session recovers by itself once the server answers again.
        #expect(try await harness.session.send(anyRoute).status == 200)
    }

    @Test(
        "a refresh that cannot reach the server keeps the session",
        arguments: [URLError.Code.notConnectedToInternet, .timedOut])
    func refreshOffline(code: URLError.Code) async throws {
        let harness = try lapsed()
        harness.backend.update { $0.refreshAnswers = [.failure(code)] }
        do {
            _ = try await harness.session.send(anyRoute)
            Issue.record("the call must fail")
        } catch {
            guard case .transport = error else {
                Issue.record("expected a transport error, got \(error)")
                return
            }
        }
        #expect(await harness.session.state.user != nil)
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
    }

    @Test("a store that refuses the write keeps the renewed session in memory")
    func unwritableStore() async throws {
        let harness = try lapsed()
        await harness.session.restore()
        harness.backend.update { $0.apiAnswers = [ScriptedBackend.unauthorized] }
        harness.store.failsWrites = true
        #expect(try await harness.session.send(anyRoute).status == 200)
        #expect(try await harness.session.send(anyRoute).status == 200)
    }

    @Test("renew exchanges the refresh token on demand and publishes the user it returns")
    func renew() async throws {
        let harness = try SessionHarness()
        try harness.store.set(Data(UserInfoFixture.pending.utf8), for: .user)
        harness.backend.update { $0.sessionAnswers = [ScriptedBackend.apiError(403, "AccountPending")] }
        guard case .signedIn(_, .pending) = await harness.session.restore() else {
            Issue.record("expected a pending account")
            return
        }
        try await harness.session.renew()
        #expect(
            await harness.session.state
                == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .active))
        #expect(harness.store.string(for: .refreshToken) == "refresh-2")
    }

    @Test("renew reports a refused or failed refresh")
    func renewFailures() async throws {
        let failing = try SessionHarness()
        failing.backend.update { $0.refreshAnswers = [ScriptedBackend.oauthError(500, "server_error")] }
        await #expect(throws: APIError.self) {
            try await failing.session.renew()
        }
        #expect(await failing.session.state.user != nil)

        let refused = try SessionHarness()
        refused.backend.update { $0.refreshAnswers = [ScriptedBackend.invalidGrant] }
        await #expect(throws: APIError.signedOut) {
            try await refused.session.renew()
        }
        #expect(await refused.session.state == .signedOut(.sessionExpired))
    }
}

@Suite("Statuses that keep the session")
struct SessionKeptTests {
    @Test(
        "a 403 never signs out and never refreshes",
        arguments: [
            "PermissionDenied", "NoProviderConnected", "ProviderAuthRequired", "UnavailableOverTransport",
            "AuthExpired",
        ])
    func forbidden(code: String) async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.apiAnswers = [ScriptedBackend.apiError(403, code)] }
        do {
            _ = try await harness.session.send(anyRoute)
            Issue.record("the call must fail")
        } catch {
            #expect(error.refusal == AccessRefusal(serverCode: code))
        }
        #expect(
            await harness.session.state
                == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .active))
        #expect(harness.server.requests(to: "/oauth/token").isEmpty)
        #expect(harness.store.string(for: .accessToken) == "access-1")
    }

    @Test("403 AccountPending and AccountSuspended change the standing and keep the session")
    func standing() async throws {
        let harness = try SessionHarness()
        await harness.session.restore()

        harness.backend.update { $0.apiAnswers = [ScriptedBackend.apiError(403, "AccountPending")] }
        await #expect(throws: APIError.self) { try await harness.session.send(anyRoute) }
        guard case .signedIn(_, .pending) = await harness.session.state else {
            Issue.record("expected a pending standing")
            return
        }

        harness.backend.update { $0.apiAnswers = [ScriptedBackend.apiError(403, "AccountSuspended")] }
        await #expect(throws: APIError.self) { try await harness.session.send(anyRoute) }
        guard case .signedIn(_, .suspended) = await harness.session.state else {
            Issue.record("expected a suspended standing")
            return
        }
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        #expect(harness.server.requests(to: "/oauth/token").isEmpty)

        // The next answer that carries the user puts the standing back.
        #expect(
            await harness.session.restore()
                == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .active))
    }

    @Test("a 429 keeps the session and carries Retry-After")
    func rateLimited() async throws {
        let harness = try SessionHarness()
        harness.backend.update {
            $0.apiAnswers = [ScriptedBackend.apiError(429, "RateLimitExceeded", headers: ["Retry-After": "42"])]
        }
        do {
            _ = try await harness.session.send(anyRoute)
            Issue.record("the call must fail")
        } catch {
            #expect(error.retryAfter == .seconds(42))
            #expect(error.status == 429)
        }
        #expect(await harness.session.state.user != nil)
    }

    @Test(
        "a 5xx and a network failure keep the session",
        arguments: [ScriptedBackend.apiError(500, "InternalError"), .failure(.networkConnectionLost)])
    func serverFault(answer: StubResponse) async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.apiAnswers = [answer] }
        await #expect(throws: APIError.self) { try await harness.session.send(anyRoute) }
        #expect(await harness.session.state.user != nil)
        #expect(harness.server.requests(to: "/oauth/token").isEmpty)
        #expect(try await harness.session.send(anyRoute).status == 200)
    }
}

extension AccessRefusal {
    /// The refusal a server code stands for, as the tests spell it.
    init(serverCode: String) {
        self =
            switch serverCode {
            case "PermissionDenied": .permissionDenied
            case "NoProviderConnected": .noProviderConnected
            case "ProviderAuthRequired": .providerAuthRequired
            case "UnavailableOverTransport": .unavailableOverTransport
            case "AuthExpired": .tokenExpired
            default: .other(ServerErrorCode(rawValue: serverCode))
            }
    }
}
