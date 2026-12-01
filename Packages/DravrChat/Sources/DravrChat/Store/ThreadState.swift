// ABOUTME: The value types a thread store publishes: the reply being written and the message that failed.
// ABOUTME: Plain Sendable values, so a view reads them without reaching into the store's own bookkeeping.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The reply a turn is writing on a stream open here.
public struct StreamingReply: Equatable, Sendable {
    /// When the message was sent: the turn's clock starts here.
    public let startedAt: Date
    /// The text streamed so far. Emptied when the server takes it back, and replaced by the
    /// stored reply when the turn finishes.
    public internal(set) var text = ""
    /// The stages and tool calls the turn has reported, each at its latest state, in the order
    /// they first appeared.
    public internal(set) var progress: [TurnProgress] = []
    /// The pieces of the reply the server has decided so far, in render order. A provider that
    /// streams no text delivers its whole reply here, in one block, before the turn ends.
    public internal(set) var blocks: [ReplyBlock] = []

    /// Creates the reply of a turn sent at `startedAt`, with nothing written yet.
    init(startedAt: Date) {
        self.startedAt = startedAt
    }

    /// Whether the server has answered anything on the stream yet: a stage, a word or a block.
    /// Until it has, the message is still on its way.
    public var hasStarted: Bool {
        !progress.isEmpty || !text.isEmpty || !blocks.isEmpty
    }

    /// Keeps the latest state of the stage or tool call `update` reports.
    mutating func record(_ update: TurnProgress) {
        if let index = progress.firstIndex(where: { $0.id == update.id && $0.kind == update.kind }) {
            progress[index] = update
        } else {
            progress.append(update)
        }
    }
}

/// A message that did not get its reply.
public struct FailedTurn: Equatable, Sendable {
    /// The row the person was shown for the message.
    public let question: ChatMessage
    /// Why the turn failed. The app words it from the cause, in the person's language.
    public let reason: TurnFailureReason
    /// Whether sending the same message again is offered: the failure is transient and the
    /// server does not already hold the question.
    public let isRetryable: Bool
}

/// The turn a store is sending or has failed to send.
struct PendingTurn {
    /// The row shown for the message until the server's own row replaces it.
    let question: ChatMessage
    /// What was sent, kept for a retry.
    let message: OutgoingMessage
    /// The rows the conversation held when the message was sent, which tell this turn's rows
    /// from the ones that were already there.
    let heldIDs: Set<String>
    /// Who the message reaches: the room, or the coach's private lane, whose work thread it is
    /// sent to.
    var audience: MessageAudience = .room
    /// Whether a read of the conversation has shown the server holds the question.
    var questionReceived = false
}
