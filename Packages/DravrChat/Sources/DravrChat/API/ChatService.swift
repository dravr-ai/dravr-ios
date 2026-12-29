// ABOUTME: The chat boundary: the server routes a thread reads and writes, as one protocol.
// ABOUTME: LiveChatService is the conformance on the session; the thread store receives a service in its initializer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Foundation

/// How the person produced a message. Read by the server's analytics only.
public enum MessageOrigin: String, Encodable, Equatable, Sendable {
    /// Written in the composer.
    case typed
    /// Sent from a composer a draft affordance filled in.
    case draft
    /// Sent in one tap from a chip.
    case chip
}

/// The body of a send: `POST /api/chat/conversations/{id}/messages`.
public struct OutgoingMessage: Encodable, Equatable, Sendable {
    /// The text to send. A tapped control's postback is sent as it is.
    public let content: String
    /// How the person produced it; `nil` means typed.
    public let origin: MessageOrigin?
    /// The room transcript entry the message quotes: a coach's "adjust plan from this", accepted
    /// only in the coach's own thread about that athlete.
    public let quoteEntryID: String?

    /// Creates a message to send.
    public init(content: String, origin: MessageOrigin? = nil, quoteEntryID: String? = nil) {
        self.content = content
        self.origin = origin
        self.quoteEntryID = quoteEntryID
    }

    private enum CodingKeys: String, CodingKey {
        case content
        case origin
        case quoteEntryID = "quote_entry_id"
    }
}

/// Which window of a conversation's messages to read.
public struct MessageWindow: Equatable, Sendable {
    /// The id of the oldest row already held: the window then holds the rows before it. `nil`
    /// reads the newest window.
    public let before: String?
    /// How many rows to read, from 1 to 200; `nil` leaves the server's 100.
    public let limit: Int?
    /// A read that does not count as the person reading: the read marker stays put.
    public let peek: Bool

    /// The newest window, read as the person reading it: the server advances their read marker.
    public static let newest = Self()

    /// Creates a window.
    public init(before: String? = nil, limit: Int? = nil, peek: Bool = false) {
        self.before = before
        self.limit = limit
        self.peek = peek
    }
}

/// What a read marker is moved up to: `POST /api/chat/conversations/{id}/read` takes one or the
/// other, never both.
public enum ReadMark: Equatable, Sendable {
    /// A row of the caller's own conversation (`up_to_message_id`).
    case message(String)
    /// An entry of the room the conversation is in (`up_to_entry_id`): how reading what other
    /// members wrote moves the marker, since their words are never rows of the caller's own
    /// conversation. The server refuses an entry of another group.
    case entry(String)
}

/// The events of one turn. The stream throws ``TurnStreamError`` when the body ends without a
/// terminal event.
public typealias TurnEventStream = AsyncThrowingStream<TurnEvent, any Error>

/// The server routes a thread reads and writes.
///
/// DravrChat is the thread domain. It depends on DravrAPI (the session and the transport) and
/// is used by the feature packages that draw rooms and threads; it holds no UI. This protocol
/// is its one boundary: ``LiveChatService`` is the live conformance, and ``ThreadStore``
/// receives a service in its initializer.
public protocol ChatService: Sendable {
    /// One page of the conversations the caller is in, newest activity first. The rooms a
    /// person is in are the rows bound to a group: there is no route that lists groups.
    ///
    /// - Parameters:
    ///   - limit: the page size, from 1 to 200.
    ///   - offset: how many rows to skip.
    /// - Returns: the page, with the total to page against.
    /// - Throws: ``APIError`` when the read fails.
    func conversations(limit: Int, offset: Int) async throws(APIError) -> ConversationList

    /// The caller's personal thread: their one continuous conversation with their agent, which
    /// home opens when they are in no room. `nil` when they have none yet; reading it forges
    /// nothing. The server resolves it, adopting the caller's newest thread of their own the
    /// first time, so every client names the same thread. The answer names the agent that leads it,
    /// in the caller's language.
    func personalThread() async throws(APIError) -> PersonalThread?

    /// Opens a topic in the caller's personal thread, forging the thread when they have none
    /// (`POST /api/chat/personal/topics`), and returns the thread. Its agent's welcome opens the
    /// topic. Home calls it for a person with no thread at all, so the app opens on their
    /// personal thread rather than on nothing.
    func openPersonalTopic() async throws(APIError) -> Conversation

    /// The caller's conversation in a group's room, opened now when they hold none
    /// (`POST /api/chat/groups/{id}/room`): 200 with the one held, else 201 with the one opened.
    /// Refused with a 403 when the caller is neither a member nor the group's human coach.
    /// ``HomeStore`` calls it for every group a member holds no room row in.
    func roomConversation(groupID: String) async throws(APIError) -> Conversation

    /// The caller's own thread about one athlete of a group they coach, opened the first time
    /// and the same thread every later time (`POST /api/chat/athletes/{id}/thread`). Only the
    /// coach and the agent read it: it is never a room, and the athlete never sees it.
    ///
    /// - Throws: ``APIError``: 403 `not_group_coach` or `coach_sharing_revoked`, 404
    ///   `not_a_member`, as the server's coaching gates refuse.
    func athleteThread(athleteUserID: String, groupID: String) async throws(APIError) -> Conversation

    /// One window of a conversation's messages, oldest first. Reading the newest window without
    /// `peek` advances the caller's read marker.
    func messages(conversationID: String, window: MessageWindow) async throws(APIError) -> MessagePage

    /// One page of a group room's transcript, oldest first.
    ///
    /// - Parameters:
    ///   - groupID: the group.
    ///   - before: the id of the oldest entry already held, or `nil` for the newest page.
    ///   - limit: the page size, from 1 to 200.
    /// - Returns: the page, with the room's roster.
    /// - Throws: ``APIError``; a 403 when the caller is neither a member nor the group's coach.
    func transcript(groupID: String, before: String?, limit: Int) async throws(APIError) -> RoomTranscript

    /// Sends `message` and returns the turn's events as they arrive.
    ///
    /// Dropping the stream does not stop the turn: the server finishes it and stores the reply.
    ///
    /// - Throws: ``APIError`` when the server refuses the turn before it begins.
    func send(_ message: OutgoingMessage, to conversationID: String) async throws(APIError) -> TurnEventStream

    /// Stops the turn answering the caller's latest question. The open stream then ends on its
    /// `done` event, carrying the stopped notice as the reply.
    ///
    /// - Returns: whether a running turn was stopped.
    func stop(conversationID: String) async throws(APIError) -> Bool

    /// Advances the caller's read marker to `mark`, or to the newest row of their own
    /// conversation when `nil`. The marker never moves back.
    ///
    /// - Throws: ``APIError``; 404 when `mark` names a row of another conversation or an entry of
    ///   another group's room.
    func markRead(conversationID: String, upTo mark: ReadMark?) async throws(APIError)

    /// The starters an empty thread of the caller's own offers (`GET /api/chat/starters`): at most
    /// three, in slot order, ranked for the agent their thread is bound to and worded in their
    /// language. The server counts each read as one showing of them, so the app reads them once
    /// each time it shows an empty thread.
    ///
    /// - Throws: ``APIError`` when the read fails.
    func starters() async throws(APIError) -> [ChatStarter]
}

/// The room a group thread shows: its roster and its entries.
public struct RoomReading: Equatable, Sendable {
    /// Every active member of the group, from the newest page read.
    public let members: [TranscriptMember]
    /// The entries, oldest first.
    public let entries: [TranscriptEntry]
}

extension ChatService {
    /// The largest page the transcript route serves, and the size the room is read in.
    public static var roomPageSize: Int { 200 }

    /// Reads the room back to `since`, the oldest row of the caller's own conversation.
    ///
    /// The newest page always comes back, so a thread with no history of its own still opens on
    /// what the room said last. Older pages follow, each read from the oldest entry the one
    /// before it held, until a page reaches `since`, comes back short, or repeats its cursor.
    /// The caller's own conversation starts at `since`, so every row it shows sits among what
    /// the room said around it.
    public func room(groupID: String, since: Date?) async throws(APIError) -> RoomReading {
        var pages: [[TranscriptEntry]] = []
        var members: [TranscriptMember] = []
        var before: String?
        while true {
            let page = try await transcript(groupID: groupID, before: before, limit: Self.roomPageSize)
            if before == nil {
                members = page.members
            }
            pages.insert(page.entries, at: 0)
            guard let oldest = page.entries.first, page.entries.count >= Self.roomPageSize, oldest.id != before else {
                break
            }
            guard let since, oldest.createdAt > since else {
                break
            }
            before = oldest.id
        }
        return RoomReading(members: members, entries: pages.flatMap(\.self))
    }
}
