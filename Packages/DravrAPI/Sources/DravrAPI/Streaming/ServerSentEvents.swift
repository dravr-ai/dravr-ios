// ABOUTME: An AsyncSequence of Server-Sent Events over any asynchronous sequence of bytes.
// ABOUTME: Works on URLSession.AsyncBytes in the app and on hand-built byte sequences in tests.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The events of an event-stream body, decoded as the bytes arrive.
///
/// ```swift
/// for try await event in ServerSentEvents(stream.bytes) {
///     switch event.event { ... }
/// }
/// ```
///
/// Use ``EventStreamBody`` instead when the route may answer with one JSON document.
public struct ServerSentEvents<Base: AsyncSequence>: AsyncSequence where Base.Element == UInt8 {
    /// The element of the sequence.
    public typealias Element = ServerSentEvent

    private let base: Base

    /// Creates the sequence of events carried by `base`.
    public init(_ base: Base) {
        self.base = base
    }

    /// Returns an iterator that reads `base` once.
    public func makeAsyncIterator() -> Iterator {
        Iterator(base: base.makeAsyncIterator())
    }

    /// Reads bytes until one completes an event.
    public struct Iterator: AsyncIteratorProtocol {
        private var base: Base.AsyncIterator
        private var parser = ServerSentEventParser()

        init(base: Base.AsyncIterator) {
            self.base = base
        }

        /// Returns the next event, or `nil` when the stream has ended.
        ///
        /// - Throws: whatever reading the underlying bytes throws.
        public mutating func next(
            isolation actor: isolated (any Actor)? = #isolation
        ) async throws(Base.Failure) -> ServerSentEvent? {
            while let byte = try await base.next(isolation: actor) {
                if let event = parser.consume(byte) {
                    return event
                }
            }
            return nil
        }
    }
}

extension ServerSentEvents: Sendable where Base: Sendable {}
