// ABOUTME: Tests that the network log line names the request and never carries a token, a query or a body.
// ABOUTME: Reads the lines back from the unified log of the test process.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrFoundation
import Foundation
import OSLog
import Testing

@Suite("Network log")
struct NetworkLogTests {
    /// The network lines this process logged that mention `marker`.
    private func lines(mentioning marker: String) throws -> [String] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let predicate = NSPredicate(format: "subsystem == %@ AND category == %@", Log.subsystem, "network")
        return try store.getEntries(matching: predicate).map(\.composedMessage).filter { $0.contains(marker) }
    }

    @Test("a refused request is logged with method, redacted URL, status and request id, and nothing secret")
    func refusedRequest() async throws {
        let server = StubServer { _ in
            ScriptedBackend.apiError(403, "PermissionDenied", headers: ["x-request-id": "req-42"])
        }
        let body = try RequestBody.json(encoding: ["refresh_token": "body-secret"])
        let request = APIRequest(
            .post, "/api/auth/logout", query: [FormField("code", "query-secret")], body: body)
        await #expect(throws: APIError.self) {
            try await server.client().send(request, accessToken: "bearer-secret")
        }

        let logged = try lines(mentioning: server.host)
        #expect(logged == ["POST \(server.baseURL)/api/auth/logout -> 403 request_id=req-42"])
        let line = try #require(logged.first)
        for secret in ["bearer-secret", "query-secret", "body-secret", "code=", "Bearer"] {
            #expect(!line.contains(secret))
        }
    }

    @Test("a transport failure is logged with its reason and no request id")
    func transportFailure() async throws {
        let server = StubServer { _ in .failure(.timedOut) }
        await #expect(throws: APIError.transport(.timedOut)) {
            try await server.client().send(
                APIRequest(.get, "/api/x", query: [FormField("token", "t-secret")]), accessToken: "bearer-secret")
        }
        let logged = try lines(mentioning: server.host)
        #expect(logged == ["GET \(server.baseURL)/api/x -> failed (timedOut) request_id=-"])
    }

    @Test("a sign-in exchange never logs the code, the verifier or the tokens it returns")
    func signInExchange() async throws {
        let harness = try SessionHarness(signedIn: false)
        harness.backend.update { $0.codeAnswers = [ScriptedBackend.oauthError(400, "invalid_grant")] }
        let request = try HostedSignIn.begin(
            configuration: harness.server.configuration(),
            locale: ClientLocale(preferredLanguages: [], appLanguage: nil), random: SystemRandomBytes())
        await #expect(throws: SignInError.self) {
            try await harness.session.signIn(code: "code-secret", request: request)
        }
        let logged = try lines(mentioning: harness.server.host)
        #expect(logged == ["POST \(harness.server.baseURL)/oauth/token -> 400 request_id=-"])
        #expect(logged.allSatisfy { !$0.contains("code-secret") && !$0.contains(request.codeVerifier) })
    }
}
