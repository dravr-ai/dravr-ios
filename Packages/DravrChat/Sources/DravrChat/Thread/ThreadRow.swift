// ABOUTME: One row of the thread on screen: a row of the caller's own conversation, or one shown from the room.
// ABOUTME: A room row carries who it belongs to; a coach's private row carries its audience.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Who reads a row of a coach's group room.
public enum MessageAudience: Hashable, Sendable {
    /// Everyone in the room.
    case room
    /// The coach and the agent alone: a row of the coach's own thread about the room's one
    /// athlete, drawn inline.
    case privateLane
}

/// Who a row shown from the room belongs to.
public struct RoomAttribution: Equatable, Sendable {
    /// A member's own words, the agent's reply to one, or a human coach's correction.
    public let speaker: TranscriptSpeaker
    /// The member the entry is attributed to; `nil` when withheld.
    public let authorUserID: String?
    /// That member's display name, else their email; `nil` when withheld.
    public let authorName: String?
    /// Attributed to the reader: their own words, or the agent's reply to them.
    public let own: Bool
    /// The author's sharing consent withholds the entry: the row has no words to show.
    public let withheld: Bool
    /// The reply a coach's correction is linked to.
    public let corrects: CorrectedReply?
    /// The display name of the coach who wrote a correction, when the entry names one.
    public let correctorName: String?
}

/// One row of a thread.
///
/// A row of the caller's own conversation is that conversation's row, untouched: the cards, the
/// controls and the retry all hang off it. A row shown from the room has an id that starts with
/// ``RoomThread/roomRowIDPrefix`` and carries ``room``.
public struct ThreadRow: Equatable, Identifiable, Sendable {
    /// The row.
    public let message: ChatMessage
    /// Who the row belongs to, when it is shown from the room.
    public let room: RoomAttribution?
    /// Who reads the row.
    public let audience: MessageAudience

    /// Creates a row.
    public init(message: ChatMessage, room: RoomAttribution? = nil, audience: MessageAudience = .room) {
        self.message = message
        self.room = room
        self.audience = audience
    }

    /// The row's id. A room row's id is never a message id: never send one to feedback, to the
    /// verdicts read or to the read marker, which takes the entry it shows instead
    /// (``RoomThread/readMark(in:)``).
    public var id: String {
        message.id
    }
}

extension ThreadRow {
    /// Whether this is the row shown for the reader's message before the server stored it: the
    /// message is being sent, or its turn failed before the server held it.
    public var isLocal: Bool {
        id.hasPrefix(ThreadStore.pendingRowIDPrefix)
    }
}
