// ABOUTME: The private lane of a coach's room of one athlete: its work thread read beside the room and sent to.
// ABOUTME: A private turn goes to the work thread, opened on first use, and its rows join the lane, never the room.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI

extension ThreadStore {
    /// Who the turn running here reaches: the room, or the coach's private lane. A reply that
    /// streams for a private turn is drawn inside the lane, and so is one the work thread awaits
    /// once no stream runs here.
    public var turnAudience: MessageAudience {
        if reply == nil {
            if laneAwaitedSince != nil {
                return .privateLane
            }
            if ownAwaitedSince != nil {
                return .room
            }
        }
        return turn?.audience ?? .room
    }

    /// The rows a message reaching `audience` joins: the caller's own conversation, or the lane.
    func rows(reaching audience: MessageAudience) -> [ChatMessage] {
        audience == .privateLane ? lane : own
    }

    /// The conversation `pending` is sent to: this thread's own, or for a private turn the coach's
    /// work thread about the room's athlete, opened now when the conversation list did not hold it.
    func destination(of pending: PendingTurn) async throws(APIError) -> String {
        guard pending.audience == .privateLane, let privateLane else {
            return conversationID
        }
        if let laneConversationID {
            return laneConversationID
        }
        let thread = try await service.athleteThread(
            athleteUserID: privateLane.athleteUserID, groupID: privateLane.groupID)
        laneConversationID = thread.id
        return thread.id
    }

    /// Reads the work thread's newest window as a peek, so reading the lane moves no read marker:
    /// the room's own marker is what the coach's reading of this thread moves.
    ///
    /// A failure stays the lane's: it is recorded in ``laneError`` and the lane keeps what it
    /// last read, while the room the coach opened loads and refreshes as it would without it.
    /// The lane's `awaiting_reply` is the work thread's, so a private turn whose stream dropped
    /// is awaited, polled and drawn in the lane until a read holds its answer.
    func readLane() async {
        guard let laneConversationID else {
            return
        }
        let generation = readGeneration
        let page: MessagePage
        do {
            page = try await service.messages(conversationID: laneConversationID, window: Self.laneWindow)
        } catch {
            guard generation == readGeneration, error != .transport(.cancelled) else {
                return
            }
            laneError = error
            return
        }
        guard generation == readGeneration else {
            return
        }
        laneError = nil
        lane = page.messages
        laneAwaitedSince = TurnRecovery.awaitedSince(page.awaitingReply, in: page.messages)
        if turn?.audience == .privateLane {
            settleFailedTurn(against: page.messages)
        }
    }

    /// The window of the work thread the lane shows: its newest rows, read without moving its marker.
    nonisolated static let laneWindow = MessageWindow(peek: true)
}
