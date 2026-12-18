// ABOUTME: Tests the plan store's pages: a week asked by its Monday is read as asked, and kept by every later read.
// ABOUTME: Paging during a read reads only the last week asked; asking for no week returns to the one holding today.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Plan store pages")
struct PlanStorePagingTests {
    /// Saturday 2026-11-28, 10:00 in UTC.
    private static func saturday() throws -> FixedClock {
        FixedClock(instant: try Date("2026-11-28T10:00:00Z", strategy: .iso8601), zone: .gmt)
    }

    private static func day(_ text: String) throws -> CivilDate {
        try #require(CivilDate(text))
    }

    /// Waits until `count` reads are held by `reader`.
    private static func untilWaiting(_ reader: ScriptedPlanReader, _ count: Int) async throws {
        while reader.waiting < count {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    @Test("a week asked by any of its days is read from its Monday, and a refresh reads it again")
    func asked() async throws {
        let reader = ScriptedPlanReader()
        let store = PlanStore(reader: reader, clock: try Self.saturday())
        await store.load()

        await store.show(week: try Self.day("2026-12-02"))

        #expect(store.askedWeek == (try Self.day("2026-11-30")))
        #expect(store.snapshot?.weekSpan.first == (try Self.day("2026-11-30")))
        #expect(store.snapshot?.isThisWeek == false)
        #expect(store.snapshot?.today == (try Self.day("2026-11-28")), "today stays the server's")
        #expect(store.state == .loaded)

        await store.refresh()
        #expect(reader.spans.map(\.first.description) == ["2026-11-23", "2026-11-30", "2026-11-30"])
    }

    @Test("a week asked for is read as asked even when the server's today is in another week")
    func notReanchored() async throws {
        // The account's today is Monday the 30th: only the week holding today follows it.
        let reader = ScriptedPlanReader(.init(today: "2026-11-30"))
        let store = PlanStore(reader: reader, clock: try Self.saturday())

        await store.show(week: try Self.day("2026-11-16"))

        #expect(reader.spans.map(\.first.description) == ["2026-11-16"])
        #expect(store.snapshot?.weekSpan.first == (try Self.day("2026-11-16")))
    }

    @Test("asking for no week reads the week holding today again")
    func backToToday() async throws {
        let reader = ScriptedPlanReader()
        let store = PlanStore(reader: reader, clock: try Self.saturday())
        await store.show(week: try Self.day("2026-11-30"))

        await store.show(week: nil)

        #expect(store.askedWeek == nil)
        #expect(store.snapshot?.weekSpan.first == (try Self.day("2026-11-23")))
        #expect(store.snapshot?.isThisWeek == true)
    }

    @Test("weeks asked while a read is under way are passed over for the last one", .timeLimit(.minutes(1)))
    func pagedDuringARead() async throws {
        let reader = ScriptedPlanReader()
        reader.hold()
        let store = PlanStore(reader: reader, clock: try Self.saturday())

        let (next, later, last) = (try Self.day("2026-11-30"), try Self.day("2026-12-07"), try Self.day("2026-12-14"))
        let first = Task { await store.show(week: next) }
        try await Self.untilWaiting(reader, 2)
        let second = Task { await store.show(week: later) }
        let third = Task { await store.show(week: last) }
        while store.askedWeek != last {
            try Task.checkCancellation()
            await Task.yield()
        }
        reader.release()
        _ = await (first.value, second.value, third.value)

        #expect(reader.spans.map(\.first.description) == ["2026-11-30", "2026-12-14"])
        #expect(store.snapshot?.weekSpan.first == last)
        #expect(store.state == .loaded)
    }

    @Test("a page that fails keeps the week held and says the read failed")
    func failedPage() async throws {
        let reader = ScriptedPlanReader()
        let store = PlanStore(reader: reader, clock: try Self.saturday())
        await store.load()
        reader.update { $0.calendarFailures = [.transport(.offline)] }

        await store.show(week: try Self.day("2026-11-30"))

        #expect(store.state == .failed(.transport(.offline)))
        #expect(store.snapshot?.weekSpan.first == (try Self.day("2026-11-23")))
        #expect(store.askedWeek == (try Self.day("2026-11-30")), "a retry reads the week asked for")

        await store.refresh()
        #expect(store.snapshot?.weekSpan.first == (try Self.day("2026-11-30")))
    }
}
