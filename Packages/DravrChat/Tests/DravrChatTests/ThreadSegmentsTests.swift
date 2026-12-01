// ABOUTME: Tests how a thread's lines are cut into what the room reads and the runs of a coach's private lane.
// ABOUTME: A private run is drawn apart under its note; a day separator ends it, and a thread with no lane is one stretch.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import DravrChat

@Suite("A thread's lines cut by audience")
struct ThreadSegmentsTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func row(_ id: String, minute: Int, day: Int = 26, audience: MessageAudience = .room) -> ThreadRow {
        let date =
            DateComponents(
                calendar: calendar, timeZone: TimeZone(identifier: "UTC"), year: 2026, month: 11, day: day, hour: 8,
                minute: minute
            ).date ?? .distantPast
        return ThreadRow(
            message: ChatMessage(id: id, role: .assistant, content: id, createdAt: date), audience: audience)
    }

    private func segments(_ rows: [ThreadRow]) -> [ThreadSegment] {
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let now = rows.last?.message.createdAt ?? .now
        return ThreadTimeline.segments(ThreadTimeline.items(for: rows, calendar: utc, now: now))
    }

    @Test("a thread with no private row is one stretch the room reads")
    func noLane() {
        let cut = segments([row("a", minute: 0), row("b", minute: 1)])

        #expect(cut.count == 1)
        guard case .shared(let items) = cut.first else {
            Issue.record("expected one shared stretch, got \(cut)")
            return
        }
        #expect(items.map(\.id) == ["day-a", "a", "b"])
    }

    @Test("each run of private rows is cut apart, between the room's rows")
    func privateRuns() {
        let cut = segments([
            row("a", minute: 0), row("p1", minute: 1, audience: .privateLane),
            row("p2", minute: 2, audience: .privateLane), row("b", minute: 3),
            row("p3", minute: 4, audience: .privateLane),
        ])

        #expect(cut.map(\.id) == ["shared-day-a", "private-p1", "shared-b", "private-p3"])
        #expect(cut[1].items.map(\.id) == ["p1", "p2"])
    }

    @Test("a day separator ends a private run, and the next private row opens another")
    func dayEndsARun() {
        let cut = segments([
            row("p1", minute: 0, day: 25, audience: .privateLane),
            row("p2", minute: 0, day: 26, audience: .privateLane),
        ])

        #expect(cut.map(\.id) == ["shared-day-p1", "private-p1", "shared-day-p2", "private-p2"])
    }
}
