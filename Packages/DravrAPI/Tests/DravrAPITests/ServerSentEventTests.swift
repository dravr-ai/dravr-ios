// ABOUTME: Tests for Server-Sent-Events framing: fields, comments, line endings and arbitrary chunk splits.
// ABOUTME: The sample stream is the six frames of the chat send route, with its 15-second keep-alive comment.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

/// A byte sequence delivered in chosen pieces, standing for a network that splits where it likes.
struct ChunkedBytes: AsyncSequence, Sendable {
    typealias Element = UInt8

    let chunks: [[UInt8]]

    /// Splits `text` into pieces of `size` bytes, so a multi-byte character can straddle two.
    init(_ text: String, chunkSize size: Int) {
        let bytes = Array(text.utf8)
        chunks = stride(from: 0, to: bytes.count, by: size).map { Array(bytes[$0..<Swift.min($0 + size, bytes.count)]) }
    }

    func makeAsyncIterator() -> Iterator {
        Iterator(chunks: chunks)
    }

    struct Iterator: AsyncIteratorProtocol {
        var chunks: [[UInt8]]
        var current: ArraySlice<UInt8> = []

        init(chunks: [[UInt8]]) {
            self.chunks = chunks
        }

        mutating func next(isolation actor: isolated (any Actor)? = #isolation) async -> UInt8? {
            while current.isEmpty {
                guard !chunks.isEmpty else {
                    return nil
                }
                current = chunks.removeFirst()[...]
                // A real network hands control back between chunks.
                await Task.yield()
            }
            return current.removeFirst()
        }
    }
}

/// The frames of one chat turn, as `crates/pierre-services/src/chat_stream.rs` names them.
enum TurnStreamFixture {
    static let text = """
        :keepalive

        event: progress
        data: {"kind":"tool","id":"t1","title":"Lecture des activités","status":"started"}

        event: delta
        data: {"delta":"Bonjour Léa, "}

        event: retract
        data: {}

        event: delta
        data: {"delta":"voilà ta semaine 🚴"}

        event: block
        data: {"type":"prose","text":"voilà ta semaine 🚴"}

        :keepalive

        event: done
        data: {"turn_id":"turn-1"}


        """

    static let events = [
        ServerSentEvent(
            event: "progress", data: #"{"kind":"tool","id":"t1","title":"Lecture des activités","status":"started"}"#),
        ServerSentEvent(event: "delta", data: #"{"delta":"Bonjour Léa, "}"#),
        ServerSentEvent(event: "retract", data: "{}"),
        ServerSentEvent(event: "delta", data: #"{"delta":"voilà ta semaine 🚴"}"#),
        ServerSentEvent(event: "block", data: #"{"type":"prose","text":"voilà ta semaine 🚴"}"#),
        ServerSentEvent(event: "done", data: #"{"turn_id":"turn-1"}"#),
    ]
}

@Suite("ServerSentEventParser")
struct ServerSentEventParserTests {
    private func parse(_ text: String) -> [ServerSentEvent] {
        var parser = ServerSentEventParser()
        return parser.consume(Array(text.utf8))
    }

    @Test("frames the six events of a chat turn and ignores keep-alive comments")
    func turnStream() {
        #expect(parse(TurnStreamFixture.text) == TurnStreamFixture.events)
    }

    @Test("an event without an event field is named message")
    func defaultName() {
        #expect(parse("data: hello\n\n") == [ServerSentEvent(event: "message", data: "hello")])
        #expect(ServerSentEvent.defaultName == "message")
    }

    @Test("several data lines are joined with a newline")
    func multiLineData() {
        #expect(parse("data: one\ndata: two\ndata:\ndata: four\n\n") == [ServerSentEvent(data: "one\ntwo\n\nfour")])
    }

    @Test("only one leading space of a value is dropped")
    func leadingSpace() {
        #expect(parse("data:tight\n\n") == [ServerSentEvent(data: "tight")])
        #expect(parse("data:  two spaces\n\n") == [ServerSentEvent(data: " two spaces")])
    }

    @Test("a frame with no data line dispatches nothing and does not leak its name into the next event")
    func noData() {
        #expect(parse("event: ping\n\n: comment\n\ndata: x\n\n") == [ServerSentEvent(data: "x")])
    }

    @Test("comments, retry and unknown fields are ignored; a field without a colon has an empty value")
    func ignoredFields() {
        #expect(parse(": c\nretry: 1000\nfoo: bar\ndata\ndata: x\n\n") == [ServerSentEvent(data: "\nx")])
    }

    @Test("the last id persists across events, and an id holding NUL is ignored")
    func ids() {
        let events = parse("id: 1\ndata: a\n\ndata: b\n\nid: bad\u{0}id\ndata: c\n\nid: 2\ndata: d\n\n")
        #expect(events.map(\.id) == ["1", "1", "1", "2"])
    }

    @Test("accepts LF, CRLF and CR line endings, mixed", arguments: ["\n", "\r\n", "\r"])
    func lineEndings(ending: String) {
        let text = "event: delta\(ending)data: a\(ending)\(ending)data: b\n\n"
        #expect(parse(text) == [ServerSentEvent(event: "delta", data: "a"), ServerSentEvent(data: "b")])
    }

    @Test("a byte order mark before the first line is skipped")
    func byteOrderMark() {
        #expect(parse("\u{FEFF}data: x\n\n") == [ServerSentEvent(data: "x")])
    }

    @Test("an event the stream ended in the middle of is dropped")
    func unfinished() {
        #expect(parse("data: whole\n\ndata: cut off\n") == [ServerSentEvent(data: "whole")])
        #expect(parse("data: no line end").isEmpty)
    }

    @Test("bytes fed one at a time give the same events as bytes fed at once")
    func byteAtATime() {
        var parser = ServerSentEventParser()
        var events: [ServerSentEvent] = []
        for byte in TurnStreamFixture.text.utf8 {
            if let event = parser.consume(byte) {
                events.append(event)
            }
        }
        #expect(events == TurnStreamFixture.events)
    }

    @Test("a CRLF split between two chunks is one line ending, not two")
    func splitCRLF() {
        var parser = ServerSentEventParser()
        var events = parser.consume(Array("data: a\r".utf8))
        events += parser.consume(Array("\n\r".utf8))
        events += parser.consume(Array("\ndata: b\r\n\r\n".utf8))
        #expect(events == [ServerSentEvent(data: "a"), ServerSentEvent(data: "b")])
    }

    @Test("an event payload decodes as JSON with the wire's rules, or reports a typed error")
    func decodePayload() throws {
        struct Delta: Decodable, Equatable {
            let delta: String
        }
        #expect(try TurnStreamFixture.events[1].decode(Delta.self) == Delta(delta: "Bonjour Léa, "))
        #expect(throws: APIError.decoding(type: "Delta", requestID: nil)) {
            try TurnStreamFixture.events[2].decode(Delta.self)
        }
    }
}

@Suite("ServerSentEvents sequence")
struct ServerSentEventsSequenceTests {
    @Test(
        "decodes the same events whatever the chunk size, including splits inside a character",
        arguments: [1, 2, 3, 5, 7, 16, 64, 4096])
    func chunkSizes(size: Int) async throws {
        var events: [ServerSentEvent] = []
        for await event in ServerSentEvents(ChunkedBytes(TurnStreamFixture.text, chunkSize: size)) {
            events.append(event)
        }
        #expect(events == TurnStreamFixture.events)
    }

    @Test("an empty stream yields nothing")
    func empty() async throws {
        var iterator = ServerSentEvents(ChunkedBytes("", chunkSize: 1)).makeAsyncIterator()
        #expect(await iterator.next() == nil)
    }

    @Test("events are yielded as they complete, before the stream ends")
    func incremental() async throws {
        var iterator = ServerSentEvents(
            ChunkedBytes("data: first\n\ndata: second\n\ndata: never finished", chunkSize: 4)
        )
        .makeAsyncIterator()
        #expect(await iterator.next() == ServerSentEvent(data: "first"))
        #expect(await iterator.next() == ServerSentEvent(data: "second"))
        #expect(await iterator.next() == nil)
    }
}
