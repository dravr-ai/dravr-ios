// ABOUTME: The group thread composition, case for case with room-thread.test.ts in dravr-platform.
// ABOUTME: Other members' words and the agent's replies join in time order; a withheld entry stays a placeholder.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import DravrChat

@Suite("composeRoomThread")
struct RoomThreadTests {
    @Test("weaves another member's turn, the agent's reply to them and their ambient line between the caller's rows")
    func weaves() throws {
        let own = try ownRows()
        let room = [
            // The caller's own turn, fanned out: left to the conversation's own rows.
            try entry(
                "t-1", at: "2026-09-14T10:00:00.100Z", own: true, author: alice, authorName: "Alice",
                content: "How was my week?", messageID: "msg-1"),
            try entry(
                "t-2", at: "2026-09-14T10:00:05.100Z", speaker: .agent, own: true, author: alice, authorName: "Alice",
                content: "Solid week, Alice.", messageID: "msg-2"),
            try entry(
                "t-3", at: "2026-09-14T11:00:00Z", content: "@coach what about my long run?", messageID: "bob-msg-1"),
            try entry(
                "t-4", at: "2026-09-14T11:00:04Z", speaker: .agent, content: "Keep it at 2h, Bob.",
                messageID: "bob-msg-2"),
            try entry("t-5", at: "2026-09-14T11:05:00Z", content: "see you saturday"),
        ]

        let thread = RoomThread.compose(own: own, room: room)

        #expect(thread.map(\.id) == ["msg-1", "msg-2", "room-t-3", "room-t-4", "room-t-5"])
        #expect(
            thread.map(\.message.content) == [
                "How was my week?", "Solid week, Alice.", "@coach what about my long run?", "Keep it at 2h, Bob.",
                "see you saturday",
            ])
        let bobTurn = thread[2]
        #expect(bobTurn.message.role == .user)
        #expect(
            bobTurn.room
                == RoomAttribution(
                    speaker: .member, authorUserID: bob, authorName: "Bob", own: false, withheld: false, corrects: nil,
                    correctorName: nil))
        let replyToBob = thread[3]
        #expect(replyToBob.message.role == .assistant)
        #expect(replyToBob.room?.speaker == .agent)
        #expect(replyToBob.room?.authorName == "Bob")
        // The caller's own rows are the conversation's, untouched.
        #expect(thread[0] == ThreadRow(message: own[0]))
        #expect(thread[1] == ThreadRow(message: own[1]))
    }

    @Test("keeps a withheld entry as a placeholder row in its place, with no author and no words")
    func withheld() throws {
        let thread = RoomThread.compose(
            own: try ownRows(), room: [try withheldEntry("t-9", at: "2026-09-14T10:00:02Z")])

        #expect(thread.map(\.id) == ["msg-1", "room-t-9", "msg-2"])
        let placeholder = thread[1]
        #expect(placeholder.message.content.isEmpty)
        #expect(
            placeholder.room
                == RoomAttribution(
                    speaker: .member, authorUserID: nil, authorName: nil, own: false, withheld: true, corrects: nil,
                    correctorName: nil))
    }

    @Test("shows the room alone for a thread with no rows of its own, and the conversation alone for an empty room")
    func aloneEitherWay() throws {
        let room = [try entry("t-1", at: "2026-09-14T09:00:00Z")]
        let own = try ownRows()

        #expect(RoomThread.compose(own: [], room: room).map(\.id) == ["room-t-1"])
        #expect(RoomThread.compose(own: own, room: []) == own.map { ThreadRow(message: $0) })
    }

    @Test("keeps an in-flight row the client stamped itself after the room it was typed into")
    func inFlightRow() throws {
        let optimistic = try message("user-1757844000000", .user, "on my way", at: "2026-09-14T12:00:00Z")
        let room = [try entry("t-3", at: "2026-09-14T11:00:00Z")]

        let thread = RoomThread.compose(own: try ownRows() + [optimistic], room: room)

        #expect(thread.map(\.id) == ["msg-1", "msg-2", "room-t-3", "user-1757844000000"])
    }

    @Test("weaves the live coach's room exactly as the server served it: the coach's own turn is the conversation's")
    func liveCapture() throws {
        let own = try Fixture.coachRoomMessages.decode(MessagePage.self).messages
        let room = try Fixture.coachTranscript.decode(RoomTranscript.self).entries

        let thread = RoomThread.compose(own: own, room: room)

        #expect(
            thread.map(\.id) == [
                "room-53b2bcbf-0d23-43a0-9ca2-4a7b54a5d8be", "room-a051b932-5723-4a7c-bbfc-f7af6d0ed8ec",
                "685975c6-1154-4467-b32a-403450b00539", "b92e06c8-cbf7-48fa-8679-165865dc3ed0",
            ])
        #expect(thread.prefix(2).allSatisfy { $0.message.role == .assistant && $0.room?.speaker == .agent })
        #expect(thread[0].room?.authorName == "Félix Morin")
        #expect(RoomThread.readMarkerRowID(in: thread) == "b92e06c8-cbf7-48fa-8679-165865dc3ed0")
    }
}

@Suite("a coach's private lane in a one-athlete room")
struct PrivateLaneTests {
    let coach = "user-coach"

    /// The coach's own room conversation: one line everyone reads.
    func coachOwn() throws -> [ChatMessage] {
        [try message("room-msg-1", .user, "Agreed. I'll rework the week tonight.", at: "2026-10-28T07:30:00Z")]
    }

    /// The athlete's words and the agent's reply to them, as the room holds them.
    func athleteRoom() throws -> [TranscriptEntry] {
        [
            try entry(
                "t-1", at: "2026-10-28T07:12:00Z", author: alice, authorName: "Alice", content: "Legs felt heavy.",
                messageID: "alice-msg-1"),
            try entry(
                "t-2", at: "2026-10-28T07:13:00Z", speaker: .agent, author: alice, authorName: "Alice",
                content: "I'd keep Thursday easy.", messageID: "alice-msg-2"),
        ]
    }

    /// The coach's thread about Alice, which nobody else reads.
    func work() throws -> [ChatMessage] {
        [
            try message("work-1", .user, "Move Thursday's threshold run to Saturday.", at: "2026-10-28T20:40:00Z"),
            ChatMessage(
                id: "work-2", role: .assistant, content: "Done. Two days change.",
                createdAt: try instant("2026-10-28T20:41:00Z"), sceneBlocks: "[]"),
        ]
    }

    @Test("draws the private rows inline in time order, each tagged private and otherwise as its thread holds it")
    func inline() throws {
        let early = try message("work-0", .user, "Plan for the week?", at: "2026-10-28T07:20:00Z")
        let work = try work()

        let thread = RoomThread.compose(own: try coachOwn(), room: try athleteRoom(), privateLane: [early] + work)

        #expect(thread.map(\.id) == ["room-t-1", "room-t-2", "work-0", "room-msg-1", "work-1", "work-2"])
        #expect(thread.map(\.audience) == [.room, .room, .privateLane, .room, .privateLane, .privateLane])
        // The private reply keeps what its card hangs off; the coach's room row is untouched.
        #expect(thread[5] == ThreadRow(message: work[1], audience: .privateLane))
        #expect(thread[3] == ThreadRow(message: try coachOwn()[0]))
    }

    @Test("never drops a private row to the room's de-duplication, and never draws one twice")
    func neverDropped() throws {
        let room =
            try athleteRoom() + [
                // An entry that names a private row: left to it, as an entry naming an own row is.
                try entry(
                    "t-3", at: "2026-10-28T20:40:00.200Z", own: true, author: coach,
                    content: "Move Thursday's threshold run to Saturday.", messageID: "work-1"),
                // The coach's own room line, fanned out: left to the conversation's row.
                try entry(
                    "t-4", at: "2026-10-28T07:30:00.100Z", own: true, author: coach,
                    content: "Agreed. I'll rework the week tonight.", messageID: "room-msg-1"),
            ]

        let thread = RoomThread.compose(own: try coachOwn(), room: room, privateLane: try work())

        #expect(thread.map(\.id) == ["room-t-1", "room-t-2", "room-msg-1", "work-1", "work-2"])
    }

    @Test("draws a row the caller's own conversation also holds once, as that conversation's row")
    func drawnOnce() throws {
        let work = try work()

        let thread = RoomThread.compose(own: try coachOwn() + [work[0]], room: try athleteRoom(), privateLane: work)

        #expect(thread.filter { $0.id == "work-1" } == [ThreadRow(message: work[0])])
        #expect(thread.map(\.id) == ["room-t-1", "room-t-2", "room-msg-1", "work-1", "work-2"])
    }

    @Test("orders rows that share an instant: the caller's own, then the private one, then the room's")
    func tieOrder() throws {
        let shared = "2026-10-28T09:00:00Z"
        let thread = RoomThread.compose(
            own: [try message("own-1", .user, "room line", at: shared)],
            room: [try entry("t-9", at: shared)],
            privateLane: [try message("work-9", .user, "private line", at: shared)])

        #expect(thread.map(\.id) == ["own-1", "work-9", "room-t-9"])
    }

    @Test("keeps the private row the client stamped itself after the room it was typed beside")
    func pendingPrivateRow() throws {
        let pending = try message("private-pending-1", .user, "Ease Sunday off", at: "2026-10-28T21:00:00Z")

        let thread = RoomThread.compose(
            own: try coachOwn(), room: try athleteRoom(), privateLane: try work() + [pending])

        #expect(thread.last == ThreadRow(message: pending, audience: .privateLane))
    }

    @Test("runs private rows apart from the rows the room reads, and together with each other")
    func privateRuns() throws {
        let calendar = utcCalendar
        let own = try row(.user, at: "2026-10-28T20:00:00Z")
        let ownPrivate = try row(.user, at: "2026-10-28T20:01:00Z", audience: .privateLane)
        let ownPrivateLater = try row(.user, at: "2026-10-28T20:02:00Z", audience: .privateLane)
        #expect(!RoomThread.isSameGroup(own, ownPrivate, calendar: calendar))
        #expect(!RoomThread.isSameGroup(ownPrivate, own, calendar: calendar))
        #expect(RoomThread.isSameGroup(ownPrivate, ownPrivateLater, calendar: calendar))

        // The agent's private reply never runs on from its reply in the room.
        let roomReply = try row(.assistant, at: "2026-10-28T20:00:00Z", room: attribution(.agent, author: alice))
        let privateReply = try row(.assistant, at: "2026-10-28T20:01:00Z", audience: .privateLane)
        #expect(!RoomThread.isSameGroup(roomReply, privateReply, calendar: calendar))
        let plainReply = try row(.assistant, at: "2026-10-28T20:01:00Z")
        #expect(RoomThread.runAuthor(of: privateReply) != RoomThread.runAuthor(of: plainReply))
        // A row tagged for the room is the row it always was.
        let plainQuestion = ThreadRow(message: try message("q", .user, "", at: "2026-10-28T20:00:00Z"))
        let taggedQuestion = ThreadRow(message: plainQuestion.message, audience: .room)
        #expect(RoomThread.runAuthor(of: taggedQuestion) == RoomThread.runAuthor(of: plainQuestion))
    }
}
