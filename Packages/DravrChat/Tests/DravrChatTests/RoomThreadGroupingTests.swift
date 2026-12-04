// ABOUTME: The room-row ids, the read marker, corrections and run grouping of a group thread.
// ABOUTME: Case for case with the roomEntryIdOf, readMarkerRowId, correction and isSameMessageGroup tests of the web client.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import DravrChat

@Suite("roomEntryIdOf")
struct RoomEntryIDTests {
    @Test("names the transcript entry a room row shows")
    func names() throws {
        let thread = RoomThread.compose(own: [], room: [try entry("8f0c6a2e-entry", at: "2026-10-28T07:12:00Z")])
        let row = try #require(thread.first)

        #expect(RoomThread.entryID(of: row) == "8f0c6a2e-entry")
    }

    @Test("is nil for a row of the caller's own conversation, whatever its id says")
    func ownRow() throws {
        #expect(RoomThread.entryID(of: ThreadRow(message: try ownRows()[0])) == nil)
        let lookalike = try message("room-msg-1", .user, "", at: "2026-10-28T07:12:00Z")
        #expect(RoomThread.entryID(of: ThreadRow(message: lookalike)) == nil)
    }
}

@Suite("readMarkerRowId")
struct ReadMarkerTests {
    @Test("names the newest row the server holds: a room row past the caller's own, sent by its entry")
    func newestRoomRow() throws {
        let rows = RoomThread.compose(
            own: try ownRows(),
            room: [try entry("t-9", at: "2026-09-14T12:00:00Z", content: "see you Saturday")])

        #expect(rows.map(\.id) == ["msg-1", "msg-2", "room-t-9"])
        #expect(RoomThread.readMarkerRowID(in: rows) == "room-t-9")
        #expect(RoomThread.readMark(in: rows) == .entry("t-9"))
    }

    @Test("names the caller's own row when it is newer than every room row")
    func newestOwn() throws {
        let rows = RoomThread.compose(
            own: try ownRows(), room: [try entry("t-1", at: "2026-09-14T09:00:00Z")])

        #expect(rows.map(\.id) == ["room-t-1", "msg-1", "msg-2"])
        #expect(RoomThread.readMarkerRowID(in: rows) == "msg-2")
        #expect(RoomThread.readMark(in: rows) == .message("msg-2"))
    }

    @Test("never names a row of the coach's private lane nor one shown before the server stored it")
    func skipsLaneAndLocal() throws {
        let pending = try message(
            ThreadStore.pendingRowIDPrefix + "q", .user, "Sending", at: "2026-09-14T13:00:00Z")
        let note = try message("lane-1", .assistant, "Private note", at: "2026-09-14T14:00:00Z")
        let rows = RoomThread.compose(
            own: try ownRows() + [pending],
            room: [try entry("t-9", at: "2026-09-14T12:00:00Z")],
            privateLane: [note])

        #expect(rows.suffix(2).map(\.id) == [pending.id, "lane-1"])
        #expect(RoomThread.readMarkerRowID(in: rows) == "room-t-9")
        #expect(RoomThread.readMark(in: rows) == .entry("t-9"))
    }

    @Test("a room holding none of the caller's own rows marks its newest entry; nothing marks nothing")
    func noneOwn() throws {
        let rows = RoomThread.compose(own: [], room: [try entry("t-9", at: "2026-09-14T12:00:00Z")])

        #expect(RoomThread.readMark(in: rows) == .entry("t-9"))
        #expect(RoomThread.readMarkerRowID(in: []) == nil)
        #expect(RoomThread.readMark(in: []) == nil)
        let laneOnly = RoomThread.compose(
            own: [], room: [], privateLane: [try message("lane-1", .assistant, "Private", at: "2026-09-14T14:00:00Z")])
        #expect(RoomThread.readMark(in: laneOnly) == nil)
    }
}

@Suite("a coach's correction in a group thread")
struct CorrectionTests {
    let corrects = CorrectedReply(entryID: "t-2", messageID: "msg-2", excerpt: "Solid week, Alice.")

    @Test("joins the athlete's own thread from the other side, linked to the reply it corrects")
    func joins() throws {
        let correction = try entry(
            "t-9", at: "2026-09-14T12:00:00Z", speaker: .correction, own: true, author: alice, authorName: "Alice",
            content: "Alice, that week was lighter than it says.", corrects: corrects)

        let thread = RoomThread.compose(own: try ownRows(), room: [correction])

        #expect(thread.map(\.id) == ["msg-1", "msg-2", "room-t-9"])
        let row = thread[2]
        // Never drawn as the athlete's own words, though it concerns them.
        #expect(row.message.role == .assistant)
        #expect(row.room?.speaker == .correction)
        #expect(row.room?.corrects == corrects)
        #expect(row.message.content == "Alice, that week was lighter than it says.")
    }

    @Test("runs neither on from the agent's reply nor from the athlete's own rows")
    func runsApart() throws {
        let calendar = utcCalendar
        let correction = attribution(.correction, author: alice, own: true)
        let reply = try row(.assistant, at: "2026-09-14T12:00:00Z")
        let first = try row(.assistant, at: "2026-09-14T12:00:00Z", room: correction)
        let second = try row(.assistant, at: "2026-09-14T12:00:10Z", room: correction)
        #expect(!RoomThread.isSameGroup(reply, second, calendar: calendar))
        #expect(RoomThread.isSameGroup(first, second, calendar: calendar))
        // Corrections concerning two athletes are two runs, each under its own name.
        let forBob = try row(.assistant, at: "2026-09-14T12:00:10Z", room: attribution(.correction, author: bob))
        #expect(!RoomThread.isSameGroup(first, forBob, calendar: calendar))
    }

    @Test("keeps the name of the coach who wrote each correction, and none for a coach whose account is gone")
    func correctorNames() throws {
        func correction(_ id: String, _ recorded: String, _ corrector: Corrector?) throws -> TranscriptEntry {
            try entry(
                id, at: recorded, speaker: .correction, own: true, author: alice, authorName: "Alice",
                content: "Not quite.",
                corrects: CorrectedReply(entryID: "reply-1", messageID: "msg-2", excerpt: "Solid week, Alice."),
                corrector: corrector)
        }
        let room = [
            try correction("c-1", "2026-09-14T12:00:00Z", Corrector(userID: "coach-camille", displayName: "Camille")),
            try correction("c-2", "2026-09-15T12:00:00Z", Corrector(userID: "coach-dana", displayName: "Dana")),
            try correction("c-3", "2026-09-16T12:00:00Z", nil),
        ]

        let thread = RoomThread.compose(own: [], room: room)

        #expect(thread.map { $0.room?.correctorName } == ["Camille", "Dana", nil])
        #expect(thread.allSatisfy { $0.room?.own == true })
    }
}

@Suite("isSameMessageGroup in a group thread")
struct RunGroupingTests {
    let calendar = utcCalendar

    @Test("gives two members' consecutive lines each their own author line")
    func twoMembers() throws {
        let fromBob = try row(.user, at: "2026-09-14T11:00:00Z", room: attribution(.member, author: bob))
        let fromCarol = try row(.user, at: "2026-09-14T11:00:10Z", room: attribution(.member, author: "user-carol"))
        let fromBobAgain = try row(.user, at: "2026-09-14T11:00:10Z", room: attribution(.member, author: bob))

        #expect(!RoomThread.isSameGroup(fromBob, fromCarol, calendar: calendar))
        #expect(RoomThread.isSameGroup(fromBob, fromBobAgain, calendar: calendar))
    }

    @Test("never runs a member's line on from the caller's own, nor a placeholder from a readable line")
    func ownAndPlaceholder() throws {
        let own = try row(.user, at: "2026-09-14T11:00:00Z")
        let fromBob = try row(.user, at: "2026-09-14T11:00:10Z", room: attribution(.member, author: bob))
        let placeholder = try row(
            .user, at: "2026-09-14T11:00:10Z", room: attribution(.member, author: nil, withheld: true))
        let bobFirst = try row(.user, at: "2026-09-14T11:00:00Z", room: attribution(.member, author: bob))

        #expect(!RoomThread.isSameGroup(own, fromBob, calendar: calendar))
        #expect(!RoomThread.isSameGroup(bobFirst, placeholder, calendar: calendar))
    }

    @Test("separates the agent's reply to another member from its reply to the caller")
    func agentReplies() throws {
        let toCaller = try row(.assistant, at: "2026-09-14T11:00:00Z")
        let toBob = try row(.assistant, at: "2026-09-14T11:00:10Z", room: attribution(.agent, author: bob))

        #expect(!RoomThread.isSameGroup(toCaller, toBob, calendar: calendar))
    }

    @Test("runs one author's rows only within five minutes and within one day")
    func window() throws {
        let first = try row(.user, at: "2026-09-14T23:56:00Z")
        let withinWindow = try row(.user, at: "2026-09-14T23:59:59Z")
        let nextDay = try row(.user, at: "2026-09-15T00:00:30Z")
        let pastWindow = try row(.user, at: "2026-09-14T23:50:59Z")

        #expect(RoomThread.isSameGroup(first, withinWindow, calendar: calendar))
        #expect(!RoomThread.isSameGroup(withinWindow, nextDay, calendar: calendar))
        #expect(!RoomThread.isSameGroup(pastWindow, first, calendar: calendar))
    }

    /// One author's two rows, when each was recorded, and whether a person in Montreal sees one
    /// run: "the same day" is their own day, whatever day it is in UTC.
    struct LocalDayCase: Sendable, CustomTestStringConvertible {
        let name: String
        let first: String
        let second: String
        let runs: Bool

        var testDescription: String { name }
    }

    static let montrealCases = [
        // 23:58 and 00:01 EDT: two local days, one UTC day.
        LocalDayCase(
            name: "local midnight, one UTC day", first: "2026-09-15T03:58:00Z", second: "2026-09-15T04:01:00Z",
            runs: false),
        // 19:58 and 20:01 EDT on 14 September, either side of UTC midnight.
        LocalDayCase(
            name: "one local day, UTC midnight", first: "2026-09-14T23:58:00Z", second: "2026-09-15T00:01:00Z",
            runs: true),
        // 01:58 EDT, then 01:02 EST after the 02:00 fall-back: four minutes apart.
        LocalDayCase(
            name: "across the fall-back", first: "2026-11-01T05:58:00Z", second: "2026-11-01T06:02:00Z", runs: true),
        // 01:58 EST, then 03:02 EDT after the 02:00 spring-forward: four minutes apart.
        LocalDayCase(
            name: "across the spring-forward", first: "2026-03-08T06:58:00Z", second: "2026-03-08T07:02:00Z", runs: true
        ),
    ]

    @Test("runs on the person's own day, not the UTC one", arguments: montrealCases)
    func localDay(_ localCase: LocalDayCase) throws {
        var montreal = Calendar(identifier: .gregorian)
        montreal.timeZone = try #require(TimeZone(identifier: "America/Montreal"))
        let first = try row(.user, at: localCase.first)
        let second = try row(.user, at: localCase.second)

        #expect(RoomThread.isSameGroup(first, second, calendar: montreal) == localCase.runs)
    }
}
