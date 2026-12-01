// ABOUTME: Tests that the Today store reads again when the athlete's day can change: at the evening and at midnight.
// ABOUTME: Moves a stepped clock to each deadline the store waits for, so no test waits for real time.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Today store follows the athlete's day")
struct TodayStoreFollowTests {
    private static func instant(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    private static func until(_ condition: () -> Bool) async throws {
        while !condition() {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    private struct Loaded {
        let store: TodayStore
        let reader: ScriptedPlanReader
        let clock: SteppedClock
    }

    /// A store over an account in Toronto whose civil today is 2026-11-29, loaded at `now` on a device in UTC.
    private func loaded(now: String, day: String = TodayFixture.body()) async throws -> Loaded {
        let reader = ScriptedPlanReader()
        reader.update { $0.day = day }
        let clock = SteppedClock(try Self.instant(now), zone: .gmt)
        let store = TodayStore(reader: reader, clock: clock)
        await store.load()
        return Loaded(store: store, reader: reader, clock: clock)
    }

    @Test("it waits for 18:00 in the account's zone, reads, then waits for midnight", .timeLimit(.minutes(1)))
    func eveningThenMidnight() async throws {
        let (store, reader, clock) = try await { ($0.store, $0.reader, $0.clock) }(loaded(now: "2026-11-29T15:00:00Z"))
        let following = Task { await store.followDayChange() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        let evening = try Self.instant("2026-11-29T23:00:00Z")
        #expect(clock.deadlines == [evening], "18:00 in Toronto, not on the device's clock")

        reader.update { $0.day = TodayFixture.body(revision: "rev-2", shows: "tomorrow", date: "2026-11-30") }
        clock.advance(to: evening)
        try await Self.until { clock.deadlines.count == 2 }

        #expect(store.response?.showsTomorrow == true)
        #expect(
            clock.deadlines.last == (try Self.instant("2026-11-30T05:00:00Z")), "then the midnight that ends the day")
    }

    @Test("after the evening it waits for midnight alone", .timeLimit(.minutes(1)))
    func afterEvening() async throws {
        let day = TodayFixture.body(shows: "tomorrow", date: "2026-11-30")
        let (store, _, clock) = try await { ($0.store, $0.reader, $0.clock) }(
            loaded(now: "2026-11-30T00:30:00Z", day: day))
        let following = Task { await store.followDayChange() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        #expect(clock.deadlines == [try Self.instant("2026-11-30T05:00:00Z")])
    }

    @Test("an evening read that still shows today is retried after a minute", .timeLimit(.minutes(1)))
    func eveningReadStillShowingToday() async throws {
        let now = try Self.instant("2026-11-30T00:30:00Z")
        let (store, reader, clock) = try await { ($0.store, $0.reader, $0.clock) }(loaded(now: "2026-11-30T00:30:00Z"))
        let following = Task { await store.followDayChange() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        #expect(clock.deadlines == [now.addingTimeInterval(60)], "19:30 in Toronto and the answer shows today")

        reader.update { $0.day = TodayFixture.body(revision: "rev-2", shows: "tomorrow", date: "2026-11-30") }
        clock.advance(to: now.addingTimeInterval(60))
        try await Self.until { clock.deadlines.count == 2 }
        #expect(store.response?.showsTomorrow == true)
        #expect(clock.deadlines.last == (try Self.instant("2026-11-30T05:00:00Z")), "then midnight")
    }

    @Test("a day that trails the clock is read again after a minute, then after twice as long", .timeLimit(.minutes(1)))
    func trailing() async throws {
        let now = try Self.instant("2026-11-30T06:00:00Z")
        let (store, reader, clock) = try await { ($0.store, $0.reader, $0.clock) }(loaded(now: "2026-11-30T06:00:00Z"))
        let following = Task { await store.followDayChange() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        #expect(
            clock.deadlines == [now.addingTimeInterval(60)],
            "Toronto's midnight has passed, so the read is retried soon")
        clock.advance(to: now.addingTimeInterval(60))
        try await Self.until { clock.deadlines.count == 2 }
        #expect(clock.deadlines.last == now.addingTimeInterval(180))

        reader.update { $0.day = TodayFixture.body(revision: "rev-2", date: "2026-11-30", today: "2026-11-30") }
        clock.advance(to: now.addingTimeInterval(180))
        try await Self.until { clock.deadlines.count == 3 }
        #expect(store.response?.today.description == "2026-11-30")
        #expect(
            clock.deadlines.last == (try Self.instant("2026-11-30T23:00:00Z")), "a current day waits for its evening")
    }

    @Test("cancelling the following task ends the wait without a read", .timeLimit(.minutes(1)))
    func cancellation() async throws {
        let (store, reader, clock) = try await { ($0.store, $0.reader, $0.clock) }(loaded(now: "2026-11-29T15:00:00Z"))
        let following = Task { await store.followDayChange() }
        try await Self.until { clock.deadlines.count == 1 }

        following.cancel()
        await following.value

        #expect(reader.dayReads.count == 1)
        #expect(store.state == .loaded)
    }
}
