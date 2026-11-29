// ABOUTME: Lays thread rows out as the screen draws them: day separators, topic rules, speakers and runs.
// ABOUTME: Rows are built as the store composes them, including room rows from transcript entries.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import DravrChat

@Suite("A thread's rows lay out as days, speakers and runs")
struct ThreadTimelineTests {
    private let now = "2026-09-14T12:00:00Z"

    private func items(_ rows: [ThreadRow]) throws -> [ThreadItem] {
        ThreadTimeline.items(for: rows, calendar: utcCalendar, now: try instant(now))
    }

    private func entries(_ items: [ThreadItem]) -> [ThreadEntry] {
        items.compactMap { item in
            if case .entry(let entry) = item { entry } else { nil }
        }
    }

    @Test("each day opens with a separator: earlier days by date, then yesterday and today")
    func daySeparators() throws {
        let rows = [
            ThreadRow(message: try message("a", .user, "one", at: "2026-09-10T08:00:00Z")),
            ThreadRow(message: try message("b", .assistant, "two", at: "2026-09-13T08:00:00Z")),
            ThreadRow(message: try message("c", .user, "three", at: "2026-09-14T08:00:00Z")),
            ThreadRow(message: try message("d", .assistant, "four", at: "2026-09-14T08:00:05Z")),
        ]
        let laid = try items(rows)
        #expect(
            laid.map(\.id) == ["day-a", "a", "day-b", "b", "day-c", "c", "d"])
        #expect(laid[0] == .day(.date(try instant("2026-09-10T00:00:00Z")), before: "a"))
        #expect(laid[2] == .day(.yesterday, before: "b"))
        #expect(laid[4] == .day(.today, before: "c"))
    }

    @Test("rows of one author within five minutes are one run; a new author or a gap opens another")
    func runs() throws {
        let rows = [
            ThreadRow(message: try message("a", .assistant, "one", at: "2026-09-14T08:00:00Z")),
            ThreadRow(message: try message("b", .assistant, "two", at: "2026-09-14T08:01:00Z")),
            ThreadRow(message: try message("c", .user, "three", at: "2026-09-14T08:02:00Z")),
            ThreadRow(message: try message("d", .user, "four", at: "2026-09-14T08:20:00Z")),
        ]
        #expect(entries(try items(rows)).map(\.startsRun) == [true, false, true, true])
    }

    @Test("a topic divider is a dated rule, never an entry, and the row after it names its author again")
    func dividers() throws {
        let divider = ChatMessage(
            id: "rule", role: .system, content: "", createdAt: try instant("2026-09-14T08:00:30Z"),
            finishReason: FinishReason.divider)
        let rows = [
            ThreadRow(message: try message("a", .assistant, "one", at: "2026-09-14T08:00:00Z")),
            ThreadRow(message: divider),
            ThreadRow(message: try message("b", .assistant, "two", at: "2026-09-14T08:01:00Z")),
        ]
        let laid = try items(rows)
        #expect(laid.map(\.id) == ["day-a", "a", "rule", "b"])
        #expect(laid[2] == .divider(id: "rule", try instant("2026-09-14T08:00:30Z")))
        #expect(entries(laid).map(\.startsRun) == [true, true])
    }

    @Test("the reader's rows are their own, the agent's are the agent's, a platform row is the platform's")
    func ownSpeakers() throws {
        let rows = [
            ThreadRow(message: try message("a", .user, "hi", at: "2026-09-14T08:00:00Z")),
            ThreadRow(message: try message("b", .assistant, "hello", at: "2026-09-14T08:00:01Z")),
            ThreadRow(message: try message("c", .system, "Plan updated", at: "2026-09-14T08:00:02Z")),
        ]
        #expect(entries(try items(rows)).map(\.speaker) == [.own, .agent, .platform])
    }

    @Test("room rows speak in their room voice, except the reader's own words, which are their own")
    func roomSpeakers() throws {
        let room = [
            try entry("e1", at: "2026-09-14T08:00:00Z"),
            try entry("e2", at: "2026-09-14T08:00:01Z", own: true, author: alice, authorName: "Alice"),
            try entry("e3", at: "2026-09-14T08:00:02Z", speaker: .agent),
            try withheldEntry("e4", at: "2026-09-14T08:00:03Z"),
        ]
        let rows = RoomThread.compose(own: [], room: room)
        #expect(
            entries(try items(rows)).map(\.speaker) == [
                .room(.memberWords(name: "Bob", isHumanCoach: false)), .own, .room(.agentReply(answering: "Bob")),
                .room(.withheldWords),
            ])
    }

    @Test("the room's human coach is named as such once the thread knows who they are")
    func humanCoachSpeaker() throws {
        let rows = RoomThread.compose(own: [], room: [try entry("e1", at: "2026-09-14T08:00:00Z")])
        let laid = ThreadTimeline.items(for: rows, calendar: utcCalendar, now: try instant(now), humanCoachID: bob)
        #expect(entries(laid).map(\.speaker) == [.room(.memberWords(name: "Bob", isHumanCoach: true))])
    }

    @Test("a correction names its coach, the member whose reply it corrects, or that it was the reader's")
    func corrections() throws {
        let corrects = CorrectedReply(entryID: "e0", messageID: nil, excerpt: "Run 20 km today")
        let coach = Corrector(userID: "user-coach", displayName: "Camille")
        let room = [
            try entry(
                "e1", at: "2026-09-14T08:00:00Z", speaker: .correction, corrects: corrects, corrector: coach),
            try entry(
                "e2", at: "2026-09-14T08:10:00Z", speaker: .correction, own: true, author: alice,
                authorName: "Alice", corrects: corrects, corrector: nil),
        ]
        let speakers = entries(try items(RoomThread.compose(own: [], room: room))).map(\.speaker)
        #expect(
            speakers == [
                .room(.correction(coach: "Camille", member: "Bob", ofReader: false, excerpt: "Run 20 km today")),
                .room(.correction(coach: nil, member: "Alice", ofReader: true, excerpt: "Run 20 km today")),
            ])
    }

    @Test("the day a date falls on is today, yesterday, or that date's start")
    func dayOf() throws {
        let today = try instant(now)
        #expect(
            ThreadTimeline.day(of: try instant("2026-09-14T00:00:01Z"), calendar: utcCalendar, now: today) == .today)
        #expect(
            ThreadTimeline.day(of: try instant("2026-09-13T23:59:59Z"), calendar: utcCalendar, now: today)
                == .yesterday)
        #expect(
            ThreadTimeline.day(of: try instant("2026-09-01T15:00:00Z"), calendar: utcCalendar, now: today)
                == .date(try instant("2026-09-01T00:00:00Z")))
    }
}
