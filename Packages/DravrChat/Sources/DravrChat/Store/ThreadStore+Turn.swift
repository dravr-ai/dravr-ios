// ABOUTME: The turn side of a thread store: sending a message, applying its stream, and settling how it ended.
// ABOUTME: A finished turn folds the stored rows in; a failed, lost or cancelled one leaves a failure a read can settle.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI

extension ThreadStore {
    /// Sends `pending` and applies its events until the turn ends.
    func run(_ pending: PendingTurn) async {
        readGeneration += 1
        failedTurn = nil
        rotatedToConversationID = nil
        notice = nil
        turn = pending
        reply = StreamingReply(startedAt: now())
        compose()

        let events: TurnEventStream
        do {
            events = try await service.send(pending.message, to: try await destination(of: pending))
        } catch {
            await fail(.refused(error))
            return
        }
        do {
            for try await event in events {
                switch event {
                case .done(let envelope):
                    await finish(envelope)
                    return
                case .failed(let failure):
                    await fail(.failed(failure))
                    return
                case .progress, .delta, .retract, .block:
                    apply(event)
                }
            }
            // A stream iterated by a cancelled task ends without an error: the cancellation is
            // the reason, not a body that lost its terminal frame.
            await fail(.stream(Task.isCancelled ? .cancelled : .endedWithoutReply))
        } catch let error as TurnStreamError {
            await fail(.stream(error))
        } catch {
            await fail(.stream(.connectionLost))
        }
    }

    /// Writes one event of a running turn into the reply being shown.
    private func apply(_ event: TurnEvent) {
        switch event {
        case .progress(let progress):
            reply?.record(progress)
        case .delta(let text):
            reply?.text += text
        case .retract:
            reply?.text = ""
        case .block(.notice(let turnNotice)):
            notice = turnNotice
        case .block(let block):
            reply?.blocks.append(block)
        case .done, .failed:
            // Terminal events end the turn; `run` handles them before anything is applied.
            break
        }
    }

    /// Folds a finished turn into the thread: the question as the server stored it, the reply,
    /// its blocks, and an agent's welcome when the turn bound one.
    private func finish(_ envelope: TurnEnvelope) async {
        let pending = turn
        endTurn()
        // The envelope's list is the reply's whole layout, whether the blocks streamed one by one
        // or arrived in a single document; a notice in it is about the turn, not the reply.
        var blocks: [ReplyBlock] = []
        for block in envelope.assistant.blocks {
            if case .notice(let turnNotice) = block {
                notice = turnNotice
            } else {
                blocks.append(block)
            }
        }
        // An empty echo means the server stored no line of its own (a stale suggestion), so the
        // row the person was shown stays as it is until the next read.
        let question = envelope.userMessage.content.isEmpty ? pending?.question : envelope.userMessage
        let answer = envelope.assistant.message
        var landed: [ChatMessage] = []
        if let question {
            landed.append(question)
        }
        // A reply may be all cards: a reconnect offer whose prose the server left empty.
        if !answer.id.isEmpty, !answer.content.isEmpty || blocks.contains(where: ReplyLayout.isCard) {
            landed.append(answer)
            if !blocks.isEmpty {
                replyBlocks[answer.id] = blocks
            }
        }
        if let welcome = envelope.welcomeMessage {
            landed.append(welcome)
        }
        // The turn is answered: a read taken while it ran may have said it was awaited.
        ownAwaitedSince = nil
        laneAwaitedSince = nil
        if pending?.audience == .privateLane {
            // A private turn's rows are the work thread's: they join the lane, never the room.
            let held = Set(lane.map(\.id))
            lane += landed.filter { !held.contains($0.id) }
        } else if let rotated = envelope.rotatedToConversationID, rotated != conversationID {
            // The server filed this turn's rows in the thread it rotated to; the next read of
            // this one says what it still holds.
            rotatedToConversationID = rotated
        } else {
            let held = Set(own.map(\.id))
            own += landed.filter { !held.contains($0.id) }
        }
        compose()
        if envelope.openedTopicDividerID != nil {
            // The divider was written before the turn's own rows: only a read draws it in place.
            await read()
        } else {
            // The turn joined the room too, and other members may have written since.
            do {
                try await readRoom()
                compose()
            } catch {
                noteRefreshFailure(error)
            }
        }
        await readLeadAfterTurn()
    }

    /// Records a failed turn, then reads the thread: the server may hold the question, or even
    /// the reply, whatever the stream said.
    ///
    /// A cancelled turn is not read: the task that would read is the one that was cancelled.
    /// The server finishes the turn regardless, and the next read of the thread settles it.
    private func fail(_ reason: TurnFailureReason) async {
        guard let pending = turn else {
            return
        }
        reply = nil
        isStopping = false
        failedTurn = FailedTurn(question: pending.question, reason: reason, isRetryable: reason.isTransient)
        compose()
        guard !Task.isCancelled else {
            return
        }
        await read()
        await readLeadAfterTurn()
    }

    /// Reads who leads once a turn has ended here, since the turn may have switched the agent, and
    /// the server may have run one whose stream failed. A turn the server still runs is read for
    /// when it ends, and one that moved the person elsewhere takes this thread's header with it.
    private func readLeadAfterTurn() async {
        guard awaitingSince == nil, rotatedToConversationID == nil else {
            return
        }
        await lead?.refresh()
    }

    /// Reads the thread again unless a turn streams here or the first read has not landed. Returns
    /// whether the read found a turn ended that no stream here had ended: a reply awaited from the
    /// server that landed, or a failed turn the server had answered. The caller then reads who leads.
    @discardableResult
    func readAgain() async -> Bool {
        guard reply == nil, loadState != .idle, loadState != .loading else {
            return false
        }
        let generation = readGeneration
        let wasAwaiting = awaitingSince != nil
        let hadFailed = failedTurn != nil
        await read()
        // A send made meanwhile discarded the read, and its own end reads who leads.
        guard generation == readGeneration else {
            return false
        }
        return (wasAwaiting && awaitingSince == nil) || (hadFailed && failedTurn == nil)
    }

    private func endTurn() {
        reply = nil
        isStopping = false
        turn = nil
    }

    /// Reads the server's rows against the failed turn: a reply that landed after all takes the
    /// failure down, and a question the server holds is no longer offered for a second send.
    func settleFailedTurn(against serverRows: [ChatMessage]) {
        guard let failed = failedTurn, var pending = turn else {
            return
        }
        switch TurnRecovery.reading(of: serverRows, heldIDs: pending.heldIDs) {
        case .answered:
            failedTurn = nil
            turn = nil
        case .waiting(let questionReceived):
            pending.questionReceived = questionReceived
            turn = pending
            failedTurn = FailedTurn(
                question: failed.question, reason: failed.reason,
                isRetryable: failed.reason.isTransient && !questionReceived)
        }
    }
}
