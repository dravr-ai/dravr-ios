// ABOUTME: Tests for the "event stream or one JSON document" rule, decided from the body's first bytes.
// ABOUTME: Covers the sniffer, split chunks, and both shapes over the live transport's byte stream.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("BodySniffer")
struct BodySnifferTests {
    private func verdict(_ text: String) -> BodySniffer.Verdict {
        BodySniffer.classify(Array(text.utf8))
    }

    @Test(
        "a body that starts with a field name or a comment is an event stream",
        arguments: ["event: done", "data: {}", "id: 1", "retry: 5", ":keepalive", "\n\n  data:x", "\u{FEFF}event:x"])
    func eventStream(text: String) {
        #expect(verdict(text) == .eventStream)
    }

    @Test(
        "a body that starts with anything else is a document",
        arguments: [#"{"turn_id":"t"}"#, "  \n{", "[1]", "<html>", "eventually", "datum", "\u{FEFF}{"])
    func document(text: String) {
        #expect(verdict(text) == .document)
    }

    @Test(
        "too few bytes to tell is undecided",
        arguments: ["", " \n", "e", "eve", "event", "dat", "retry", "i", "\u{FEFF}"])
    func undecided(text: String) {
        #expect(verdict(text) == .undecided)
    }

    @Test("part of a byte order mark is undecided")
    func partialByteOrderMark() {
        #expect(BodySniffer.classify([0xEF]) == .undecided)
        #expect(BodySniffer.classify([0xEF, 0xBB]) == .undecided)
        #expect(BodySniffer.classify([0xEF, 0x41]) == .document)
    }
}

@Suite("EventStreamBody")
struct EventStreamBodyTests {
    private let envelope = #"{"turn_id":"turn-1","assistant":{"message":{"content":"Réinitialisé 🙂"}}}"#

    private func elements(_ text: String, chunkSize: Int) async throws -> [EventStreamElement] {
        var elements: [EventStreamElement] = []
        for await element in EventStreamBody(ChunkedBytes(text, chunkSize: chunkSize)) {
            elements.append(element)
        }
        return elements
    }

    @Test("an event stream yields its events, whatever the chunk size", arguments: [1, 3, 8, 4096])
    func stream(size: Int) async throws {
        #expect(
            try await elements(TurnStreamFixture.text, chunkSize: size) == TurnStreamFixture.events.map { .event($0) })
    }

    @Test(
        "a JSON envelope answered instead of a stream is one document, whatever the chunk size",
        arguments: [1, 3, 8, 4096])
    func document(size: Int) async throws {
        #expect(try await elements(envelope, chunkSize: size) == [.document(Data(envelope.utf8))])
    }

    @Test("leading whitespace before either shape is tolerated")
    func leadingWhitespace() async throws {
        #expect(try await elements("\n\ndata: x\n\n", chunkSize: 1) == [.event(ServerSentEvent(data: "x"))])
        #expect(try await elements("\n {}", chunkSize: 1) == [.document(Data("\n {}".utf8))])
    }

    @Test("a byte order mark is dropped from a document")
    func byteOrderMark() async throws {
        #expect(try await elements("\u{FEFF}{}", chunkSize: 2) == [.document(Data("{}".utf8))])
    }

    @Test("an empty or blank body yields nothing, and a body too short to tell is a document")
    func shortBodies() async throws {
        #expect(try await elements("", chunkSize: 1).isEmpty)
        #expect(try await elements("eve", chunkSize: 1) == [.document(Data("eve".utf8))])
        #expect(try await elements(" \n", chunkSize: 1) == [.document(Data(" \n".utf8))])
    }

    @Test("an event that completes inside the sniffed prefix is not lost")
    func eventInsidePrefix() async throws {
        #expect(
            try await elements("data:\n\ndata: y\n\n", chunkSize: 4096) == [
                .event(ServerSentEvent(data: "")), .event(ServerSentEvent(data: "y")),
            ])
    }

    @Test("an authenticated stream over the live transport yields the turn's events")
    func liveStream() async throws {
        let harness = try SessionHarness()
        let bytes = Array(TurnStreamFixture.text.utf8)
        let cut = bytes.count / 2
        harness.backend.update {
            $0.apiAnswers = [
                .http(
                    status: 200, headers: ["Content-Type": "text/event-stream", "x-request-id": "turn-req"],
                    chunks: [Data(bytes[..<cut]), Data(bytes[cut...])])
            ]
        }
        let request = APIRequest(
            .post, "/api/chat/conversations/c1/messages", body: try .json(encoding: ["content": "salut"]),
            accept: .eventStream)
        let stream = try await harness.session.open(request)
        #expect(stream.status == 200)
        #expect(stream.requestID == "turn-req")
        var elements: [EventStreamElement] = []
        for try await element in stream.body {
            elements.append(element)
        }
        #expect(elements == TurnStreamFixture.events.map { .event($0) })
        #expect(harness.server.requests.last?.header("Accept") == "text/event-stream, application/json")
    }

    @Test("a slash command's JSON answer over the live transport is one document, despite the event-stream header")
    func liveDocument() async throws {
        let harness = try SessionHarness()
        let envelope = envelope
        harness.backend.update {
            $0.apiAnswers = [
                .http(status: 200, headers: ["Content-Type": "text/event-stream"], chunks: [Data(envelope.utf8)])
            ]
        }
        let stream = try await harness.session.open(
            APIRequest(.post, "/api/chat/conversations/c1/messages", accept: .eventStream))
        var elements: [EventStreamElement] = []
        for try await element in stream.body {
            elements.append(element)
        }
        #expect(elements == [.document(Data(envelope.utf8))])
    }

    @Test("a stream refused before it starts is a typed error, and a 401 is renewed and retried")
    func liveRefusals() async throws {
        let refused = try SessionHarness()
        refused.backend.update {
            $0.apiAnswers = [ScriptedBackend.apiError(429, "QuotaExceeded", headers: ["Retry-After": "60"])]
        }
        do {
            _ = try await refused.session.open(anyRoute)
            Issue.record("the stream must be refused")
        } catch {
            #expect(error.status == 429)
            #expect(error.retryAfter == .seconds(60))
        }
        #expect(await refused.session.state.user != nil)

        let lapsed = try SessionHarness()
        try lapsed.store.set(Data("access-lapsed".utf8), for: .accessToken)
        let stream = try await lapsed.session.open(anyRoute)
        #expect(stream.status == 200)
        #expect(lapsed.server.requests(to: anyRoute.path).map(\.bearer) == ["access-lapsed", "access-2"])
        #expect(lapsed.tokenRequests(grant: "refresh_token").count == 1)
    }
}
