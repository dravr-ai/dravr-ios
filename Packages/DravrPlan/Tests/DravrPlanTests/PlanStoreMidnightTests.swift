// ABOUTME: Tests that the plan store reads again at the athlete's midnight in the account's zone, and stops with its task.
// ABOUTME: Moves a stepped clock to each deadline the store waits for, so no test waits for real time.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Plan store follows the athlete's midnight")
struct PlanStoreMidnightTests {
    private static func instant(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    private static func toronto() throws -> TimeZone {
        try #require(TimeZone(identifier: "America/Toronto"))
    }

    /// Yields until `condition` holds; the suite's time limit ends a wait that never does.
    private static func until(_ condition: () -> Bool) async throws {
        while !condition() {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// A loaded store with the reader and the clock it reads through.
    private struct Loaded {
        let store: PlanStore
        let reader: ScriptedPlanReader
        let clock: SteppedClock
    }

    /// A store over an account in Toronto whose today is `today`, loaded on a device in UTC at `now`.
    private func loadedStore(now: String, today: String) async throws -> Loaded {
        var script = ScriptedPlanReader.Script()
        script.today = today
        script.timeZone = "America/Toronto"
        let reader = ScriptedPlanReader(script)
        let clock = SteppedClock(try Self.instant(now), zone: .gmt)
        let store = PlanStore(reader: reader, clock: clock)
        await store.load()
        return Loaded(store: store, reader: reader, clock: clock)
    }

    @Test("it waits for midnight in the account's zone, reads, then waits for the next one", .timeLimit(.minutes(1)))
    func readsAtMidnight() async throws {
        let loaded = try await loadedStore(now: "2026-11-28T15:00:00Z", today: "2026-11-28")
        let (store, reader, clock) = (loaded.store, loaded.reader, loaded.clock)
        #expect(store.timeZone == (try Self.toronto()))
        let following = Task { await store.followMidnight() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        let midnight = try Self.instant("2026-11-29T05:00:00Z")
        #expect(clock.deadlines == [midnight], "the wait is for Toronto's midnight, not the device's")
        #expect(reader.seasonReads == 1)

        reader.update { $0.today = "2026-11-29" }
        clock.advance(to: midnight)
        try await Self.until { clock.deadlines.count == 2 }

        #expect(reader.seasonReads == 2)
        #expect(store.snapshot?.today.description == "2026-11-29")
        #expect(clock.deadlines.last == (try Self.instant("2026-11-30T05:00:00Z")))
    }

    @Test("before any answer it waits for midnight in the device's zone", .timeLimit(.minutes(1)))
    func deviceZoneFirst() async throws {
        let clock = SteppedClock(try Self.instant("2026-11-28T15:00:00Z"), zone: try Self.toronto())
        let store = PlanStore(reader: ScriptedPlanReader(), clock: clock)
        #expect(store.timeZone == (try Self.toronto()))
        let following = Task { await store.followMidnight() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        #expect(clock.deadlines == [try Self.instant("2026-11-29T05:00:00Z")])
    }

    @Test(
        "a today that trails the clock is read again after a minute, then after twice as long",
        .timeLimit(.minutes(1)))
    func trailingToday() async throws {
        let now = try Self.instant("2026-11-29T06:00:00Z")
        let loaded = try await loadedStore(now: "2026-11-29T06:00:00Z", today: "2026-11-28")
        let (store, reader, clock) = (loaded.store, loaded.reader, loaded.clock)
        let following = Task { await store.followMidnight() }
        defer { following.cancel() }

        try await Self.until { clock.deadlines.count == 1 }
        let firstRetry = now.addingTimeInterval(60)
        #expect(clock.deadlines == [firstRetry], "Toronto's midnight has passed, so the read is retried soon")

        clock.advance(to: firstRetry)
        try await Self.until { clock.deadlines.count == 2 }
        #expect(reader.seasonReads == 2)
        let secondRetry = firstRetry.addingTimeInterval(120)
        #expect(clock.deadlines.last == secondRetry)

        reader.update { $0.today = "2026-11-29" }
        clock.advance(to: secondRetry)
        try await Self.until { clock.deadlines.count == 3 }
        #expect(reader.seasonReads == 3)
        let midnight = try Self.instant("2026-11-30T05:00:00Z")
        #expect(clock.deadlines.last == midnight, "a current today waits for midnight")
    }

    @Test("cancelling the following task ends the wait without a read", .timeLimit(.minutes(1)))
    func cancellation() async throws {
        let loaded = try await loadedStore(now: "2026-11-28T15:00:00Z", today: "2026-11-28")
        let (store, reader, clock) = (loaded.store, loaded.reader, loaded.clock)
        let following = Task { await store.followMidnight() }
        try await Self.until { clock.deadlines.count == 1 }

        following.cancel()
        await following.value

        #expect(reader.seasonReads == 1)
        #expect(store.state == .loaded)
    }
}
