// ABOUTME: The typed events of a send route's response body, read as the bytes arrive.
// ABOUTME: Reads both shapes the route answers with: an event stream, and a slash command's single JSON envelope.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import Foundation

/// Turns one Server-Sent Event of a turn's stream into a ``TurnEvent``.
enum TurnFrame {
    private enum Name {
        static let progress = "progress"
        static let delta = "delta"
        static let retract = "retract"
        static let block = "block"
        static let done = "done"
        static let failed = "failed"
    }

    private struct Delta: Decodable {
        let delta: String?
    }

    /// Returns the event `frame` carries, or `nil` for a frame a client does not act on.
    ///
    /// - Throws: ``TurnStreamError/unreadableReply`` when a `done` frame holds no envelope.
    static func event(for frame: ServerSentEvent) throws(TurnStreamError) -> TurnEvent? {
        switch frame.event {
        case Name.progress:
            // Progress is advisory: a snapshot this build cannot read is one status line less.
            return (try? frame.decode(TurnProgress.self)).map(TurnEvent.progress)
        case Name.delta:
            // A slice with no text appends nothing, so it is not an event.
            guard let text = (try? frame.decode(Delta.self))?.delta, !text.isEmpty else {
                return nil
            }
            return .delta(text)
        case Name.retract:
            return .retract
        case Name.block:
            // The envelope of the `done` frame repeats every block, and is decoded strictly.
            return (try? frame.decode(ReplyBlock.self)).map(TurnEvent.block)
        case Name.done:
            // A terminal frame this build cannot read ends the turn without a reply to show.
            guard let turn = try? frame.decode(TurnEnvelope.self) else {
                throw .unreadableReply
            }
            return .done(turn)
        case Name.failed:
            // An unreadable failure still ends the turn; it then names no cause.
            return .failed((try? frame.decode(TurnFailure.self)) ?? TurnFailure())
        default:
            return nil
        }
    }

    /// Returns the events a slash command's single JSON answer stands for: each block of its
    /// envelope, then the envelope.
    ///
    /// - Throws: ``TurnStreamError/unreadableReply`` when the document is not an envelope.
    static func events(forDocument data: Data) throws(TurnStreamError) -> [TurnEvent] {
        // A body that is neither an event stream nor an envelope holds no reply to show.
        guard let turn = try? WireCoding.makeDecoder().decode(TurnEnvelope.self, from: data) else {
            throw .unreadableReply
        }
        return turn.assistant.blocks.map(TurnEvent.block) + [.done(turn)]
    }
}

/// The events of one turn, decoded from the bytes of the send route's response body.
///
/// ```swift
/// for try await event in TurnEvents(stream.bytes) {
///     switch event {
///     case .delta(let text): bubble += text
///     case .retract: bubble = ""
///     case .done(let turn): show(turn)
///     ...
///     }
/// }
/// ```
///
/// The sequence ends after its terminal event. A body that ends without one throws: the stream
/// was lost, and only a read of the conversation says whether the reply was written.
public struct TurnEvents<Base: AsyncSequence>: AsyncSequence where Base.Element == UInt8 {
    /// The element of the sequence.
    public typealias Element = TurnEvent

    private let base: Base

    /// Creates the events carried by `base`.
    public init(_ base: Base) {
        self.base = base
    }

    /// Returns an iterator that reads `base` once.
    public func makeAsyncIterator() -> Iterator {
        Iterator(body: EventStreamBody(base).makeAsyncIterator())
    }

    /// Reads frames until one is an event a client acts on.
    public struct Iterator: AsyncIteratorProtocol {
        private var body: EventStreamBody<Base>.Iterator
        private var pending: [TurnEvent] = []
        private var finished = false

        init(body: EventStreamBody<Base>.Iterator) {
            self.body = body
        }

        /// Returns the next event, or `nil` after the terminal one.
        ///
        /// - Throws: ``TurnStreamError`` when the body breaks off, ends without a terminal
        ///   frame, or carries a reply this build cannot read.
        public mutating func next(
            isolation actor: isolated (any Actor)? = #isolation
        ) async throws(TurnStreamError) -> TurnEvent? {
            if !pending.isEmpty {
                return pending.removeFirst()
            }
            guard !finished else {
                return nil
            }
            while true {
                let element: EventStreamElement?
                do {
                    element = try await body.next(isolation: actor)
                } catch {
                    finished = true
                    throw Self.streamError(for: error)
                }
                guard let element else {
                    finished = true
                    throw .endedWithoutReply
                }
                switch element {
                case .document(let data):
                    finished = true
                    pending = try TurnFrame.events(forDocument: data)
                    return pending.removeFirst()
                case .event(let frame):
                    guard let event = try decode(frame) else {
                        continue
                    }
                    finished = event.isTerminal
                    return event
                }
            }
        }

        private mutating func decode(_ frame: ServerSentEvent) throws(TurnStreamError) -> TurnEvent? {
            do {
                return try TurnFrame.event(for: frame)
            } catch {
                finished = true
                throw error
            }
        }

        private static func streamError(for error: any Error) -> TurnStreamError {
            if error is CancellationError {
                return .cancelled
            }
            if let urlError = error as? URLError, urlError.code == .cancelled {
                return .cancelled
            }
            return .connectionLost
        }
    }
}

extension TurnEvents: Sendable where Base: Sendable {}
