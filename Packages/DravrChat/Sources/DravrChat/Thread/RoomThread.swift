// ABOUTME: Composes the thread a group conversation shows: the room woven through the caller's own conversation.
// ABOUTME: A port of composeRoomThread, runAuthorOf and isSameMessageGroup from the web and mobile clients.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The thread a group conversation renders.
///
/// The server keeps one conversation per member and a shared transcript of the room; the thread
/// on screen is composed on the client from both. These functions are the same rules the web
/// and mobile clients apply (`packages/chat-utils/src/room-thread.ts` in dravr-platform).
public enum RoomThread {
    /// The id prefix of a row shown from the room. A room entry's id is never a message id, so
    /// the prefix is what keeps a room row from being read as one of the caller's own rows.
    public static let roomRowIDPrefix = "room-"

    /// Rows from the same author closer than this are drawn as one group.
    public static let groupWindow: TimeInterval = 5 * 60

    /// Composes the thread: the room, with the caller's own conversation in it and, for a coach
    /// in a room of one athlete, the rows of the coach's private thread about that athlete.
    ///
    /// The caller's own rows stay exactly as their conversation holds them, and every room entry
    /// that is one of them (its `messageID` names a row the conversation holds) is left to that
    /// row. Every other entry joins as a room row: another member's words, the agent's reply to
    /// them, the caller's own room chatter, and each entry the author's sharing consent
    /// withholds, which keeps its place as a placeholder.
    ///
    /// Each private row joins once, tagged ``MessageAudience/privateLane``; one the caller's own
    /// conversation also holds is drawn once, as that conversation's row. A room entry naming a
    /// private row is left to it.
    ///
    /// Every input arrives oldest first and keeps its own order. They are merged by time: the
    /// caller's own row first when two share an instant, then the private row, then the room's.
    ///
    /// - Parameters:
    ///   - own: the rows of the caller's own conversation, oldest first.
    ///   - room: the room's entries, oldest first.
    ///   - privateLane: the rows of a coach's thread about the room's one athlete, oldest first.
    /// - Returns: the thread, oldest first.
    public static func compose(
        own: [ChatMessage],
        room: [TranscriptEntry],
        privateLane: [ChatMessage] = []
    ) -> [ThreadRow] {
        let ownIDs = Set(own.map(\.id))
        let privateRows =
            privateLane
            .filter { !ownIDs.contains($0.id) }
            .map { ThreadRow(message: $0, audience: .privateLane) }
        let held = ownIDs.union(privateRows.map(\.id))
        let joining =
            room
            .filter { entry in
                guard let messageID = entry.messageID, !messageID.isEmpty else {
                    return true
                }
                return !held.contains(messageID)
            }
            .map(roomRow)
        return merge(merge(own.map { ThreadRow(message: $0) }, privateRows), joining)
    }

    /// The transcript entry id a room row shows, or `nil` for a row that is not one: the id a
    /// coach's "adjust plan from this" quotes.
    public static func entryID(of row: ThreadRow) -> String? {
        guard row.room != nil, row.id.hasPrefix(roomRowIDPrefix) else {
            return nil
        }
        let entryID = String(row.id.dropFirst(roomRowIDPrefix.count))
        return entryID.isEmpty ? nil : entryID
    }

    /// The row a thread's read marker reaches: the newest the server holds that is either one of
    /// the caller's own conversation or one shown from the room, whose entry the marker's route
    /// takes as `up_to_entry_id`. So reading what another member wrote, which is never a row of
    /// the caller's own conversation, moves the marker past it: that is what clears a coach's
    /// unread athlete. Never a row of a coach's private lane, which belongs to another
    /// conversation the route refuses, nor a row shown before the server stored it. `nil` while
    /// the thread holds no such row.
    public static func readMarkerRowID(in rows: [ThreadRow]) -> String? {
        rows.last(where: isMarkable)?.id
    }

    /// What the read marker is moved to for ``readMarkerRowID(in:)``'s row: the row itself, or
    /// the room entry it shows.
    public static func readMark(in rows: [ThreadRow]) -> ReadMark? {
        guard let row = rows.last(where: isMarkable) else {
            return nil
        }
        if let entryID = entryID(of: row) {
            return .entry(entryID)
        }
        return .message(row.id)
    }

    /// Whether the read marker may name `row`: stored by the server, and the caller's own or the room's.
    private static func isMarkable(_ row: ThreadRow) -> Bool {
        !row.isLocal && (isOwnRow(row) || entryID(of: row) != nil)
    }

    /// Whether `row` is one of the caller's own conversation: neither shown from the room nor
    /// drawn from the coach's private lane.
    public static func isOwnRow(_ row: ThreadRow) -> Bool {
        row.room == nil && row.audience == .room
    }

    /// Who a row is drawn as, for grouping a run: the caller and the agent by role, a room row
    /// by who it belongs to.
    ///
    /// Two members' lines never share one author line, and a withheld entry never runs on from a
    /// readable one. A human coach's correction is its own author, never a run of the agent's
    /// replies, and a run of corrections concerns one athlete. A row of a coach's private lane
    /// never runs on from a row the room reads, nor a room row from it.
    public static func runAuthor(of row: ThreadRow) -> String {
        let role = row.message.role.rawValue
        if row.audience == .privateLane {
            return "private:\(role)"
        }
        guard let room = row.room else {
            return role
        }
        if room.speaker == .correction, !room.withheld {
            return "correction:\(room.authorUserID ?? "")"
        }
        if room.own {
            return role
        }
        if room.withheld {
            return "withheld:\(room.speaker.rawValue)"
        }
        return "\(room.speaker.rawValue):\(room.authorUserID ?? "")"
    }

    /// Whether two consecutive rows belong to one visual group: the same author, on the same
    /// day of `calendar`, within ``groupWindow`` of each other.
    public static func isSameGroup(_ previous: ThreadRow, _ next: ThreadRow, calendar: Calendar) -> Bool {
        guard runAuthor(of: previous) == runAuthor(of: next) else {
            return false
        }
        let first = previous.message.createdAt
        let second = next.message.createdAt
        guard calendar.isDate(first, inSameDayAs: second) else {
            return false
        }
        return abs(second.timeIntervalSince(first)) <= groupWindow
    }

    /// The room entry as a thread row. A member's words are a `user` row; the agent's reply and
    /// the human coach's correction of one speak from the other side of the thread, whoever
    /// reads them.
    private static func roomRow(_ entry: TranscriptEntry) -> ThreadRow {
        ThreadRow(
            message: ChatMessage(
                id: roomRowIDPrefix + entry.id,
                role: entry.speaker == .member ? .user : .assistant,
                content: entry.content ?? "",
                createdAt: entry.createdAt),
            room: RoomAttribution(
                speaker: entry.speaker,
                authorUserID: entry.authorUserID,
                authorName: entry.authorDisplayName,
                own: entry.own,
                withheld: entry.withheld,
                corrects: entry.corrects,
                correctorName: entry.corrector?.displayName))
    }

    /// Two row lists, each oldest first, as one in time order: `first`'s row ahead when two
    /// share an instant, and each list's own order kept.
    private static func merge(_ first: [ThreadRow], _ second: [ThreadRow]) -> [ThreadRow] {
        var merged: [ThreadRow] = []
        merged.reserveCapacity(first.count + second.count)
        var firstIndex = first.startIndex
        var secondIndex = second.startIndex
        while firstIndex < first.endIndex || secondIndex < second.endIndex {
            let takesSecond =
                secondIndex < second.endIndex
                && (firstIndex >= first.endIndex
                    || second[secondIndex].message.createdAt < first[firstIndex].message.createdAt)
            if takesSecond {
                merged.append(second[secondIndex])
                secondIndex += 1
            } else {
                merged.append(first[firstIndex])
                firstIndex += 1
            }
        }
        return merged
    }
}
