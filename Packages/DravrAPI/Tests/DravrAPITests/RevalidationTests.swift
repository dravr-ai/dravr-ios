// ABOUTME: Tests for conditional reads: the ETag a response carries, If-None-Match on the next request, a 304 answer.
// ABOUTME: Runs through the live URLSession transport, so what goes on the wire is the real header.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Conditional reads")
struct RevalidationTests {
    @Test("a response carries the entity tag the route sent")
    func entityTag() async throws {
        let server = StubServer { _ in .json(200, "{}", headers: ["ETag": "\"abc\""]) }
        let response = try await server.client().send(APIRequest(.get, "/api/me/today"), accessToken: "t")
        #expect(response.entityTag == "\"abc\"")
        #expect(!response.isNotModified)
    }

    @Test("a response from a route with no entity tag carries none")
    func noEntityTag() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        let response = try await server.client().send(APIRequest(.get, "/api/me/today"), accessToken: "t")
        #expect(response.entityTag == nil)
    }

    @Test("a request sends the tag it holds as If-None-Match, and none when it holds none")
    func sendsIfNoneMatch() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        let client = try server.client()
        _ = try await client.send(APIRequest(.get, "/api/me/today", ifNoneMatch: "\"abc\""), accessToken: "t")
        _ = try await client.send(APIRequest(.get, "/api/me/today"), accessToken: "t")

        #expect(server.requests.map { $0.header("If-None-Match") } == ["\"abc\"", nil])
    }

    @Test("a 304 to a conditional request is the answer the caller holds, with no body")
    func notModified() async throws {
        let server = StubServer { _ in .http(status: 304, headers: ["ETag": "\"abc\""], chunks: []) }
        let response = try await server.client().send(
            APIRequest(.get, "/api/me/today", ifNoneMatch: "\"abc\""), accessToken: "t")
        #expect(response.isNotModified)
        #expect(response.data.isEmpty)
        #expect(response.entityTag == "\"abc\"")
    }

    @Test("a 304 to a request that held no tag is an unexpected status, as any other redirection is")
    func unconditionalNotModified() async throws {
        let server = StubServer { _ in .http(status: 304, chunks: []) }
        await #expect(throws: APIError.unexpectedStatus(status: 304, requestID: nil, retryAfter: nil)) {
            try await server.client().send(APIRequest(.get, "/api/me/today"), accessToken: "t")
        }
    }
}
