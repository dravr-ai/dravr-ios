// ABOUTME: Reads a body that is either a Server-Sent-Events stream or one JSON document.
// ABOUTME: Decides from the body's first bytes, never from Content-Type, as the chat send route requires.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// One element of a body that may or may not be an event stream.
public enum EventStreamElement: Equatable, Sendable {
    /// The body is an event stream, and this is its next event.
    case event(ServerSentEvent)
    /// The body is not an event stream. This is all of it, and the only element.
    case document(Data)
}

/// Tells an event-stream body from a document by its first bytes.
///
/// The chat send route answers a slash command with one JSON document even when the client asked
/// for an event stream, so the header cannot be trusted. An event stream's first line always
/// starts with a field name or a comment colon; a JSON document starts with `{`.
public enum BodySniffer {
    /// What the bytes seen so far say about the body.
    public enum Verdict: Equatable, Sendable {
        /// The body starts like an event stream.
        case eventStream
        /// The body starts like something else.
        case document
        /// Too few bytes to tell.
        case undecided
    }

    static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]
    private static let whitespace: Set<UInt8> = [0x20, 0x09, 0x0A, 0x0D]
    private static let linePrefixes: [[UInt8]] = ["event:", "data:", "id:", "retry:", ":"].map { Array($0.utf8) }

    /// Classifies the first `bytes` of a body.
    public static func classify(_ bytes: some Collection<UInt8>) -> Verdict {
        var rest = Array(bytes)
        if rest.starts(with: byteOrderMark) {
            rest.removeFirst(byteOrderMark.count)
        } else if byteOrderMark.starts(with: rest) {
            return .undecided
        }
        let content = rest.drop(while: whitespace.contains)
        var couldStillMatch = false
        for prefix in linePrefixes {
            if content.starts(with: prefix) {
                return .eventStream
            }
            if prefix.starts(with: content) {
                couldStillMatch = true
            }
        }
        return couldStillMatch ? .undecided : .document
    }
}

/// Where an ``EventStreamBody`` iterator is in its body.
private enum EventStreamPhase {
    case sniffing
    case streaming
    case finished
}

/// A response body read as events when it is an event stream, and as one document otherwise.
///
/// ```swift
/// for try await element in stream.body {
///     switch element {
///     case .event(let event): handle(event)          // progress, delta, retract, block, done, failed
///     case .document(let data): handleEnvelope(data) // a slash command's single JSON answer
///     }
/// }
/// ```
///
/// An empty body yields nothing.
public struct EventStreamBody<Base: AsyncSequence>: AsyncSequence where Base.Element == UInt8 {
    /// The element of the sequence.
    public typealias Element = EventStreamElement

    private let base: Base

    /// Creates the reader of `base`.
    public init(_ base: Base) {
        self.base = base
    }

    /// Returns an iterator that reads `base` once.
    public func makeAsyncIterator() -> Iterator {
        Iterator(base: base.makeAsyncIterator())
    }

    /// Sniffs the body, then yields its events or its single document.
    public struct Iterator: AsyncIteratorProtocol {
        private var base: Base.AsyncIterator
        private var phase = EventStreamPhase.sniffing
        private var buffer: [UInt8] = []
        private var parser = ServerSentEventParser()
        private var pending: [ServerSentEvent] = []

        init(base: Base.AsyncIterator) {
            self.base = base
        }

        /// Returns the next element, or `nil` when the body has ended.
        ///
        /// - Throws: whatever reading the underlying bytes throws.
        public mutating func next(
            isolation actor: isolated (any Actor)? = #isolation
        ) async throws(Base.Failure) -> EventStreamElement? {
            if phase == .sniffing {
                if let document = try await sniff(isolation: actor) {
                    return .document(document)
                }
            }
            guard phase == .streaming else {
                return nil
            }
            if !pending.isEmpty {
                return .event(pending.removeFirst())
            }
            while let byte = try await base.next(isolation: actor) {
                if let event = parser.consume(byte) {
                    return .event(event)
                }
            }
            phase = .finished
            return nil
        }

        /// Reads until the body's kind is known. Returns the whole body when it is a document;
        /// returns `nil` after moving to `streaming` or `finished`.
        private mutating func sniff(isolation actor: isolated (any Actor)?) async throws(Base.Failure) -> Data? {
            var verdict = BodySniffer.Verdict.undecided
            while verdict == .undecided, let byte = try await base.next(isolation: actor) {
                buffer.append(byte)
                verdict = BodySniffer.classify(buffer)
            }
            switch verdict {
            case .eventStream:
                phase = .streaming
                pending = parser.consume(buffer)
                buffer.removeAll()
                return nil
            case .document:
                while let byte = try await base.next(isolation: actor) {
                    buffer.append(byte)
                }
                phase = .finished
                return document()
            case .undecided:
                // The body ended before it could be told apart: a few bytes that are not an
                // event stream are a short document, and nothing at all is nothing.
                phase = .finished
                let body = document()
                return body.isEmpty ? nil : body
            }
        }

        private func document() -> Data {
            let content =
                buffer.starts(with: BodySniffer.byteOrderMark)
                ? buffer.dropFirst(BodySniffer.byteOrderMark.count) : buffer[...]
            return Data(content)
        }
    }
}

extension EventStreamBody: Sendable where Base: Sendable {}
