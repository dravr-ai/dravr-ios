// ABOUTME: The observable state of one open thread: its composed rows, the turn being answered, and a failed send.
// ABOUTME: Owns the reads, the optimistic send, the stream's events and the live-update polling; the UI binds to it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Foundation
public import Observation

/// One open thread.
///
/// A group room's thread is composed from the caller's own conversation and the room's
/// transcript; any other thread is its conversation alone. The store reads both, sends a
/// message with its row shown at once, applies the turn's events as they arrive, and reads the
/// server again on the cadence ``LiveUpdatePolicy`` sets, because nothing is pushed.
///
/// ```swift
/// let store = ThreadStore(
///     conversationID: room.id, groupID: room.groupID, service: LiveChatService(session: session))
/// await store.load()
/// await store.send("How was my week?")
/// ```
///
/// The view calls ``load()`` in a `.task`, ``setForeground(_:)`` when the scene phase changes,
/// and draws from ``rows``, ``reply``, ``awaitingSince`` and ``failedTurn``.
@MainActor
@Observable
public final class ThreadStore {
    /// Where the first read of the thread stands.
    public enum LoadState: Equatable, Sendable {
        /// Nothing has been read.
        case idle
        /// The first read is in flight.
        case loading
        /// The thread has been read at least once.
        case loaded
        /// The first read failed; nothing is shown.
        case failed(APIError)
    }

    /// The conversation this thread posts to.
    public let conversationID: String
    /// The group whose room this thread is, or `nil` for a thread that is its conversation alone.
    public let groupID: String?
    /// The coach's private lane, for a coach in a room of one athlete; `nil` for any other thread.
    public let privateLane: PrivateLane?
    /// Who the next send reaches. Only a thread with a ``privateLane`` honours ``MessageAudience/privateLane``;
    /// every other thread sends to its room or its conversation.
    public var audience = MessageAudience.room
    /// The coach's work thread the private lane is read from and sent to; `nil` until it is known.
    public internal(set) var laneConversationID: String?

    /// Where the first read stands.
    public private(set) var loadState = LoadState.idle
    /// The thread, oldest first: the caller's own rows, the message being sent, and the room.
    public internal(set) var rows: [ThreadRow] = []
    /// The room's roster; empty for a thread that is not a room.
    public private(set) var members: [TranscriptMember] = []
    /// The caller's feedback on the rows read.
    public private(set) var feedback: [MessageFeedback] = []
    /// Whether older rows of the caller's own conversation remain to be read.
    public private(set) var hasEarlier = false
    /// Whether the earlier rows are being read; a second ask is ignored until they land.
    public private(set) var isLoadingEarlier = false
    /// The reply being written on a stream open here; `nil` when no turn runs here.
    public internal(set) var reply: StreamingReply?
    /// Since when the server has been writing a reply that does not stream here, such as after
    /// the app was reopened mid-turn. The thread is polled while this is set. A reply the coach's
    /// private lane awaits counts too: a private turn whose stream dropped is answered there.
    public var awaitingSince: Date? {
        laneAwaitedSince ?? ownAwaitedSince
    }
    /// The message that did not get its reply, until it is retried, superseded or a read of the
    /// thread holds its answer.
    public internal(set) var failedTurn: FailedTurn?
    /// The blocks of the replies that arrived on a stream here, by reply id. A reply read from
    /// history has none: its cards are rebuilt from the row.
    public internal(set) var replyBlocks: [String: [ReplyBlock]] = [:]
    /// The latest platform notice a turn carried: a fact about the turn, not part of a reply.
    public internal(set) var notice: ReplyNotice?
    /// The conversation the last turn moved the person to (`/reset`, `/group create`); the UI
    /// opens it in place of this one.
    public internal(set) var rotatedToConversationID: String?
    /// Why the last read after the first one failed; the rows already shown stay.
    public internal(set) var refreshError: APIError?
    /// Why the last read of the coach's private lane failed. The lane is secondary to the room:
    /// the room loads and refreshes without it, and the lane keeps the rows it last read.
    public internal(set) var laneError: APIError?
    /// Whether a stop has been asked of the turn running here.
    public internal(set) var isStopping = false

    let service: any ChatService
    private let policy: LiveUpdatePolicy
    let now: () -> Date
    var own: [ChatMessage] = []
    var room: [TranscriptEntry] = []
    /// The rows of the coach's work thread, drawn inline for a room with a private lane.
    var lane: [ChatMessage] = []
    var turn: PendingTurn?
    /// Since when the server has been writing a reply in the caller's own conversation.
    var ownAwaitedSince: Date?
    /// Since when the server has been writing a reply in the coach's work thread.
    var laneAwaitedSince: Date?
    private var isForeground = true
    /// Bumped by every send, so a read that was in flight when a message was sent is discarded
    /// instead of landing after the message's row and wiping it.
    var readGeneration = 0
    private var pollTask: Task<Void, Never>?

    /// Creates the store of one thread.
    ///
    /// - Parameters:
    ///   - conversationID: the caller's conversation.
    ///   - groupID: the group whose room the conversation is in, if it is in one.
    ///   - privateLane: the coach's private lane, for a coach in a room of one athlete.
    ///   - service: the chat routes; ``LiveChatService`` in the app.
    ///   - policy: when the thread reads the server again.
    ///   - now: the wall clock, for the row shown while a message is being sent.
    public init(
        conversationID: String,
        groupID: String?,
        privateLane: PrivateLane? = nil,
        service: any ChatService,
        policy: LiveUpdatePolicy = LiveUpdatePolicy(clock: ContinuousClock()),
        now: @escaping () -> Date = Date.init
    ) {
        self.conversationID = conversationID
        self.groupID = groupID
        self.privateLane = privateLane
        self.laneConversationID = privateLane?.workConversationID
        self.service = service
        self.policy = policy
        self.now = now
    }

    /// Reads the thread for the first time. Does nothing once it has been read.
    public func load() async {
        guard loadState == .idle || isFailedLoad else {
            return
        }
        loadState = .loading
        await read()
    }

    /// Reads the thread again: the newest window of the caller's own rows, then the room.
    ///
    /// Does nothing while a turn streams here: its own events write the reply, and a read
    /// racing it would drop rows.
    public func refresh() async {
        guard reply == nil, loadState != .idle, loadState != .loading else {
            return
        }
        await read()
    }

    /// Reads the window of the caller's own rows before the oldest one held, and the room back
    /// to it.
    public func loadEarlier() async {
        guard hasEarlier, !isLoadingEarlier, let oldest = own.first else {
            return
        }
        isLoadingEarlier = true
        defer { isLoadingEarlier = false }
        do {
            let page = try await service.messages(
                conversationID: conversationID, window: MessageWindow(before: oldest.id))
            let held = Set(own.map(\.id))
            own = page.messages.filter { !held.contains($0.id) } + own
            hasEarlier = page.hasMore
            try await readRoom()
            refreshError = nil
        } catch {
            noteRefreshFailure(error)
        }
        compose()
    }

    /// Tells the store whether the thread is on screen in the foreground. Returning to the
    /// foreground reads the thread once; leaving it stops the polling.
    public func setForeground(_ isForeground: Bool) async {
        let wasForeground = self.isForeground
        self.isForeground = isForeground
        guard policy.readsOnForegroundChange(from: wasForeground, to: isForeground) else {
            return
        }
        await refresh()
        pollIfNeeded()
    }

    /// Sends a message and applies its turn as it arrives.
    ///
    /// The message's row is shown at once. Does nothing for empty text, while a turn already
    /// runs here (one turn runs at a time per conversation), or before the thread has been read:
    /// a send discards the reads in flight, so one sent during the first read would leave the
    /// thread never read. The composer offers sending once ``loadState`` is ``LoadState/loaded``.
    ///
    /// - Parameters:
    ///   - content: the text to send; a tapped control's postback is sent as it is.
    ///   - display: what the row shows until the server echoes the line it stored, such as a
    ///     tapped control's label in place of its postback.
    ///   - origin: how the person produced the message; `nil` means typed.
    ///   - quoteEntryID: the room entry a coach's question quotes.
    public func send(
        _ content: String,
        display: String? = nil,
        origin: MessageOrigin? = nil,
        quoteEntryID: String? = nil
    ) async {
        guard !content.isEmpty, reply == nil, loadState == .loaded else {
            return
        }
        let question = ChatMessage(
            id: Self.pendingRowIDPrefix + UUID().uuidString, role: .user, content: display ?? content,
            createdAt: now())
        let reaches: MessageAudience = privateLane == nil ? .room : audience
        await run(
            PendingTurn(
                question: question,
                message: OutgoingMessage(content: content, origin: origin, quoteEntryID: quoteEntryID),
                heldIDs: Set(rows(reaching: reaches).map(\.id)), audience: reaches))
    }

    /// Sends the failed message again. Does nothing unless ``failedTurn`` offers a retry.
    public func retry() async {
        guard let failedTurn, failedTurn.isRetryable, reply == nil, let turn else {
            return
        }
        await run(
            PendingTurn(
                question: ChatMessage(
                    id: turn.question.id, role: .user, content: turn.question.content, createdAt: now()),
                message: turn.message,
                heldIDs: Set(rows(reaching: turn.audience).map(\.id)), audience: turn.audience))
    }

    /// Asks the server to stop the turn running here. The stream then ends on its own, carrying
    /// the stopped notice as the reply.
    public func stop() async {
        guard reply != nil, !isStopping else {
            return
        }
        isStopping = true
        let running = turn?.audience == .privateLane ? laneConversationID ?? conversationID : conversationID
        do {
            _ = try await service.stop(conversationID: running)
        } catch {
            // The turn keeps running and its stream still ends it; only the request to stop
            // was lost, so the control is offered again.
            isStopping = false
        }
    }

    /// Advances the caller's read marker to the newest row of their own conversation on screen.
    /// A reply that arrived on a stream is not marked read by the server: the view calls this
    /// once the reply is on screen.
    public func markRead() async {
        let newest = rows.last { $0.room == nil && !$0.id.hasPrefix(Self.pendingRowIDPrefix) }
        guard let newest else {
            return
        }
        do {
            try await service.markRead(conversationID: conversationID, upTo: newest.id)
        } catch {
            // The view cancels a mark whose row a newer one replaced, as when a read lands the
            // turn's own rows over the pending one: that is not a failed read.
            noteRefreshFailure(error)
        }
    }

    /// Records why a read after the first one failed, unless URL loading only cancelled it: the
    /// task that asked was cancelled, the server was never heard from, and the thread on screen
    /// is no less current for it, so the person is not told the device is offline.
    func noteRefreshFailure(_ error: APIError) {
        guard error != .transport(.cancelled) else {
            return
        }
        refreshError = error
    }
}

// MARK: - Reads

extension ThreadStore {
    /// The id prefix of the row shown while its message is being sent. The server never issues
    /// an id with it, so such a row is never named to the read marker.
    nonisolated static let pendingRowIDPrefix = "pending-"

    private var isFailedLoad: Bool {
        if case .failed = loadState {
            return true
        }
        return false
    }

    private var conditions: LiveConditions {
        LiveConditions(awaitingReply: awaitingSince != nil, isStreaming: reply != nil, isForeground: isForeground)
    }

    func read() async {
        let generation = readGeneration
        do {
            let page = try await service.messages(conversationID: conversationID, window: .newest)
            guard generation == readGeneration else {
                return
            }
            apply(page)
            try await readRoom()
            await readLane()
            guard generation == readGeneration else {
                return
            }
            refreshError = nil
            loadState = .loaded
        } catch {
            guard generation == readGeneration else {
                return
            }
            if loadState == .loading {
                // A first read cancelled before the server answered failed nothing: the next
                // load reads again.
                loadState = error == .transport(.cancelled) ? .idle : .failed(error)
            } else {
                noteRefreshFailure(error)
            }
        }
        compose()
        pollIfNeeded()
    }

    func readRoom() async throws(APIError) {
        guard let groupID else {
            return
        }
        let generation = readGeneration
        let reading = try await service.room(groupID: groupID, since: own.first?.createdAt)
        guard generation == readGeneration else {
            return
        }
        room = reading.entries
        members = reading.members
    }

    /// Takes the newest window as the server holds it. Rows read earlier that precede the
    /// window are kept; when the window no longer joins them, it replaces everything.
    private func apply(_ page: MessagePage) {
        if let first = page.messages.first, let joint = own.firstIndex(where: { $0.id == first.id }) {
            own = Array(own[..<joint]) + page.messages
        } else {
            own = page.messages
            hasEarlier = page.hasMore
        }
        feedback = page.feedback
        ownAwaitedSince = TurnRecovery.awaitedSince(page.awaitingReply, in: page.messages)
        if turn?.audience != .privateLane {
            settleFailedTurn(against: page.messages)
        }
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

    func compose() {
        var shown = own.filter(\.role.isDisplayed)
        var lanes = lane.filter(\.role.isDisplayed)
        if let turn, !turn.questionReceived {
            if turn.audience == .privateLane {
                lanes.append(turn.question)
            } else {
                shown.append(turn.question)
            }
        }
        rows = RoomThread.compose(own: shown, room: room, privateLane: lanes)
    }

    private func pollIfNeeded() {
        guard pollTask == nil, policy.pollDelay(for: conditions) != nil else {
            return
        }
        pollTask = Task { [weak self, policy] in
            await policy.poll(
                while: { self?.conditions ?? .unwatched },
                read: { await self?.refresh() })
            self?.pollTask = nil
        }
    }
}
