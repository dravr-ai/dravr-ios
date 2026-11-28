// ABOUTME: Builders for the rows and room entries the thread-composition tests weave together.
// ABOUTME: Mirror the fixtures of room-thread.test.ts in dravr-platform, so each Swift case reads as its TypeScript twin.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

@testable import DravrChat

let alice = "user-alice"
let bob = "user-bob"

/// A room entry another member (or the agent answering them) wrote: Bob's line by default.
func entry(
    _ id: String,
    at createdAt: String,
    speaker: TranscriptSpeaker = .member,
    own: Bool = false,
    author: String? = bob,
    authorName: String? = "Bob",
    content: String? = "hello room",
    messageID: String? = nil,
    corrects: CorrectedReply? = nil,
    corrector: Corrector? = nil
) throws -> TranscriptEntry {
    TranscriptEntry(
        id: id, speaker: speaker, withheld: false, own: own, authorUserID: author,
        authorDisplayName: authorName, content: content, messageID: messageID, corrects: corrects,
        corrector: corrector, createdAt: try instant(createdAt))
}

/// A withheld entry exactly as the server sends it: its place, nothing else.
func withheldEntry(_ id: String, at createdAt: String) throws -> TranscriptEntry {
    TranscriptEntry(
        id: id, speaker: .member, withheld: true, own: false, authorUserID: nil, authorDisplayName: nil,
        content: nil, messageID: nil, corrects: nil, corrector: nil, createdAt: try instant(createdAt))
}

/// A row of a conversation.
func message(_ id: String, _ role: MessageRole, _ content: String, at createdAt: String) throws -> ChatMessage {
    ChatMessage(id: id, role: role, content: content, createdAt: try instant(createdAt))
}

/// The caller's own two rows: a question and its reply.
func ownRows() throws -> [ChatMessage] {
    [
        try message("msg-1", .user, "How was my week?", at: "2026-09-14T10:00:00Z"),
        try message("msg-2", .assistant, "Solid week, Alice.", at: "2026-09-14T10:00:05Z"),
    ]
}

/// A room attribution, for the grouping tests that build a row by hand.
func attribution(
    _ speaker: TranscriptSpeaker,
    author: String?,
    own: Bool = false,
    withheld: Bool = false
) -> RoomAttribution {
    RoomAttribution(
        speaker: speaker, authorUserID: author, authorName: author, own: own, withheld: withheld, corrects: nil,
        correctorName: nil)
}

/// A row for the grouping tests: a role, an instant, and where it is shown from.
func row(
    _ role: MessageRole,
    at createdAt: String,
    room: RoomAttribution? = nil,
    audience: MessageAudience = .room
) throws -> ThreadRow {
    ThreadRow(
        message: ChatMessage(id: UUID().uuidString, role: role, content: "", createdAt: try instant(createdAt)),
        room: room, audience: audience)
}

/// The calendar the grouping tests read days in, fixed so the result does not depend on the
/// machine's time zone.
var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}
