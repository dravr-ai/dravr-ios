// ABOUTME: Reads a conversation's rows against a turn whose reply the client never received on its stream.
// ABOUTME: A port of replyLandedSince, readLostTurn and awaitedSince from the web and mobile clients.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// What a read of the conversation says about a turn that failed or lost its stream.
///
/// The server finishes a turn whether or not anyone is still reading it, so a failure the
/// client saw stands only until a read of the conversation holds the reply. The rules are the
/// ones `packages/chat-utils/src/lost-turn.ts` and `conversation.ts` apply in dravr-platform.
public enum TurnRecovery {
    /// What one read makes of the turn.
    public enum Reading: Equatable, Sendable {
        /// The read holds the reply: the failure comes down and the reply shows from the rows.
        case answered
        /// The reply has not landed. `questionReceived` says whether the server holds the
        /// turn's question, so the client draws its own copy only when the server never got one.
        case waiting(questionReceived: Bool)
    }

    /// Whether `rows` hold the reply to a question the client sent while it held `heldIDs`.
    ///
    /// The question is the last `user` row outside `heldIDs`, and the answer is an `assistant`
    /// row after it. "Any reply the client did not hold" is not enough: an earlier turn's late
    /// reply can land between two reads, and it answers nothing here. No question outside
    /// `heldIDs` means the server never received the turn, so nothing it holds answers it.
    public static func replyLanded(in rows: [ChatMessage], since heldIDs: Set<String>) -> Bool {
        guard let question = rows.lastIndex(where: { $0.role == .user && !heldIDs.contains($0.id) }) else {
            return false
        }
        return rows[rows.index(after: question)...].contains { $0.role == .assistant }
    }

    /// Reads `rows`, exactly as the server holds them, against a turn sent while the client
    /// held `heldIDs`.
    public static func reading(of rows: [ChatMessage], heldIDs: Set<String>) -> Reading {
        if replyLanded(in: rows, since: heldIDs) {
            return .answered
        }
        return .waiting(questionReceived: rows.contains { $0.role == .user && !heldIDs.contains($0.id) })
    }

    /// When the reply the server says it is still writing was asked for, or `nil` when nothing
    /// is awaited.
    ///
    /// The flag is the server's, but the client may already hold the answer (a read that raced
    /// the reply), so a reply after the question in `rows` settles it whatever the flag says.
    public static func awaitedSince(_ awaiting: AwaitingReply?, in rows: [ChatMessage]) -> Date? {
        guard let awaiting else {
            return nil
        }
        if let question = rows.firstIndex(where: { $0.id == awaiting.questionID }) {
            let heldBefore = Set(rows[..<question].map(\.id))
            if replyLanded(in: rows, since: heldBefore) {
                return nil
            }
        }
        return awaiting.askedAt
    }
}
