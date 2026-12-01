// ABOUTME: Tests the live PlanClient's Today read over the real URLSession transport and signed-in session.
// ABOUTME: Checks the path, the locale, If-None-Match, the entity tag that comes back, and a 304.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@Suite("Today client")
struct TodayClientTests {
    @Test("reads Today with the app's locale and the session's token, holding no tag the first time")
    func firstRead() async throws {
        let server = StubServer { _ in .headed(200, headers: ["ETag": "\"rev-1\""], body: TodayFixture.body()) }
        let client = PlanClient(session: try server.signedInSession(), locale: "fr")

        let answer = try await client.today(ifNoneMatch: nil)

        guard case .fresh(let response, let tag) = answer else {
            Issue.record("expected the day, got \(answer)")
            return
        }
        #expect(response.sessions.first?.title == "Threshold run")
        #expect(tag == "\"rev-1\"")
        let request = try #require(server.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/api/me/today")
        #expect(request.query == "locale=fr")
        #expect(request.header("If-None-Match") == nil)
        #expect(request.header("Authorization") == "Bearer \(StubServer.accessToken)")
    }

    @Test("sends the tag it holds, and a 304 is the answer unchanged")
    func revalidation() async throws {
        let server = StubServer { _ in .headed(304, headers: ["ETag": "\"rev-1\""], body: "") }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")

        let answer = try await client.today(ifNoneMatch: "\"rev-1\"")

        #expect(answer == .unchanged)
        #expect(server.requests.first?.header("If-None-Match") == "\"rev-1\"")
    }

    @Test("a body that is not Today is a decoding error, not an empty day")
    func broken() async throws {
        let server = StubServer { _ in .json(200, #"{"sessions": []}"#) }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")

        let error = await #expect(throws: APIError.self) {
            try await client.today(ifNoneMatch: nil)
        }
        guard case .decoding? = error else {
            Issue.record("expected a decoding error, got \(String(describing: error))")
            return
        }
    }

    @Test("a refusal arrives as the server's error, and no network as a transport failure")
    func failures() async throws {
        let refusing = StubServer { _ in .json(503, #"{"error":"unavailable"}"#) }
        let offline = StubServer { _ in .failure(.notConnectedToInternet) }

        let refused = await #expect(throws: APIError.self) {
            try await PlanClient(session: try refusing.signedInSession(), locale: "en").today(ifNoneMatch: nil)
        }
        #expect(refused?.status == 503)
        await #expect(throws: APIError.transport(.offline)) {
            try await PlanClient(session: try offline.signedInSession(), locale: "en").today(ifNoneMatch: nil)
        }
    }
}
