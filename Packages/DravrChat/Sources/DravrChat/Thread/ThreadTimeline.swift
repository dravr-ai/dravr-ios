// ABOUTME: Lays a thread's rows out for the screen: a separator per day, who speaks each row, and where a run begins.
// ABOUTME: Pure rules over ThreadRow, so the view only draws; grouping is RoomThread.isSameGroup, as on the web.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The day a separator names, relative to the reader's today.
public enum ThreadDay: Equatable, Sendable {
    /// The reader's today.
    case today
    /// The day before.
    case yesterday
    /// Any earlier or later day, at its start in the reader's calendar.
    case date(Date)
}

/// Who a row of the thread speaks as.
public enum ThreadSpeaker: Equatable, Sendable {
    /// The reader.
    case own
    /// The agent.
    case agent
    /// Anyone else in a group room, the agent answering there included, or a placeholder for
    /// words a member's sharing consent withholds: ``RoomVoice`` says which.
    case room(RoomVoice)
    /// The platform: a row it wrote that is not a divider.
    case platform
}

/// One row of the thread as the screen draws it.
public struct ThreadEntry: Equatable, Identifiable, Sendable {
    /// The row.
    public let row: ThreadRow
    /// Who it speaks as.
    public let speaker: ThreadSpeaker
    /// Whether it opens a run: the row that carries the author's name and avatar. A row that
    /// continues a run of the same author within ``RoomThread/groupWindow`` carries neither.
    public let startsRun: Bool

    /// The row's id.
    public var id: String {
        row.id
    }
}

/// One line of the thread on screen.
public enum ThreadItem: Equatable, Identifiable, Sendable {
    /// The separator before the first row of a day. Its id is the row's that follows it.
    case day(ThreadDay, before: String)
    /// A topic divider the platform wrote, drawn as a dated rule.
    case divider(id: String, Date)
    /// A row someone wrote.
    case entry(ThreadEntry)

    /// The line's id, stable across reads.
    public var id: String {
        switch self {
        case .day(_, let before): "day-" + before
        case .divider(let id, _): id
        case .entry(let entry): entry.id
        }
    }
}

/// Turns a thread's rows into the lines the screen draws.
///
/// ```swift
/// let items = ThreadTimeline.items(for: store.rows, calendar: .current, now: .now, humanCoachID: coachID)
/// ```
public enum ThreadTimeline {
    /// The lines of `rows`, oldest first: a day separator before each day's first row, then every
    /// row as an entry, except the platform's contentless topic dividers, which are rules.
    ///
    /// - Parameters:
    ///   - rows: the thread, oldest first, as ``ThreadStore/rows`` holds it.
    ///   - calendar: the reader's calendar, which says where a day ends.
    ///   - now: the reader's now, which says which day is today.
    ///   - humanCoachID: the user id of the room's human coach, once its group is read; `nil`
    ///     outside a room or before then, and no member's line then carries the coach role.
    /// - Returns: the lines, oldest first.
    public static func items(
        for rows: [ThreadRow], calendar: Calendar, now: Date, humanCoachID: String? = nil
    ) -> [ThreadItem] {
        var items: [ThreadItem] = []
        items.reserveCapacity(rows.count + 1)
        var previous: ThreadRow?
        for row in rows {
            let createdAt = row.message.createdAt
            if previous.map({ !calendar.isDate($0.message.createdAt, inSameDayAs: createdAt) }) ?? true {
                items.append(.day(day(of: createdAt, calendar: calendar, now: now), before: row.id))
            }
            if isDivider(row) {
                items.append(.divider(id: row.id, createdAt))
                // A rule breaks a run: the row after it names its author again.
                previous = row
                continue
            }
            let continues =
                previous.map { !isDivider($0) && RoomThread.isSameGroup($0, row, calendar: calendar) } ?? false
            let speaker = speaker(of: row, humanCoachID: humanCoachID)
            items.append(.entry(ThreadEntry(row: row, speaker: speaker, startsRun: !continues)))
            previous = row
        }
        return items
    }

    /// Who `row` speaks as. The reader's own words in a room are their own, as anywhere else.
    public static func speaker(of row: ThreadRow, humanCoachID: String? = nil) -> ThreadSpeaker {
        guard let room = row.room else {
            switch row.message.role {
            case .user: return .own
            case .system: return .platform
            default: return .agent
            }
        }
        let voice = RoomVoice.of(room, humanCoachID: humanCoachID)
        return voice == .ownWords ? .own : .room(voice)
    }

    /// The day `date` falls on, relative to `now`.
    public static func day(of date: Date, calendar: Calendar, now: Date) -> ThreadDay {
        if calendar.isDate(date, inSameDayAs: now) {
            return .today
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        {
            return .yesterday
        }
        return .date(calendar.startOfDay(for: date))
    }

    /// Whether `row` is a topic divider: a contentless platform row the thread draws as a rule.
    public static func isDivider(_ row: ThreadRow) -> Bool {
        row.room == nil && row.message.role == .system && row.message.finishReason == FinishReason.divider
    }
}
