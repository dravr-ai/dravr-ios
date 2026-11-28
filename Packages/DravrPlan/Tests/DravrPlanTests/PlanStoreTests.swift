// ABOUTME: Tests the observable plan store: load, refresh, failure that keeps the plan, reset, and re-anchoring.
// ABOUTME: Runs on the main actor against a scripted reader and a clock set to a chosen instant and zone.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Plan store")
struct PlanStoreTests {
    private static let toronto = TimeZone(identifier: "America/Toronto") ?? .gmt

    /// Saturday 2026-11-28, 10:00 in Toronto.
    private static func saturdayMorning() throws -> FixedClock {
        FixedClock(instant: try Date("2026-11-28T15:00:00Z", strategy: .iso8601), zone: toronto)
    }

    /// How many times a test yields to let a task it started reach its first suspension.
    private static let patience = 100

    /// Waits until `count` reads are held by `reader`.
    private static func untilWaiting(_ reader: ScriptedPlanReader, _ count: Int) async throws {
        while reader.waiting < count {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    private func store(_ reader: ScriptedPlanReader) throws -> PlanStore {
        PlanStore(reader: reader, clock: try Self.saturdayMorning())
    }

    @Test("starts idle with nothing held")
    func idle() throws {
        let store = try store(ScriptedPlanReader())
        #expect(store.state == .idle)
        #expect(store.snapshot == nil)
    }

    @Test("a load reads the season and the device's week, once")
    func load() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)

        await store.load()

        #expect(store.state == .loaded)
        let snapshot = try #require(store.snapshot)
        #expect(snapshot.today.description == "2026-11-28")
        #expect(snapshot.todayDay.plan?.sessions.map(\.workout) == ["Long run, 90 min"])
        #expect(snapshot.season?.goalRace.name == "Spring Half Marathon")
        #expect(reader.seasonReads == 1)
        #expect(reader.spans.map(\.first.description) == ["2026-11-23"])

        await store.load()
        #expect(reader.seasonReads == 1, "a held answer is not read again by load")
    }

    @Test("an athlete with no plan loads, with only their workouts")
    func noPlan() async throws {
        let reader = ScriptedPlanReader(.init(season: .success(.withoutPlan), calendar: .withoutPlan))
        let store = try store(reader)

        await store.load()

        #expect(store.state == .loaded)
        #expect(store.snapshot?.season == nil)
        #expect(store.snapshot?.week.allSatisfy { $0.plan == nil } == true)
    }

    @Test("a refresh reads again and replaces the snapshot")
    func refresh() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()
        reader.update { $0.season = .success(.withoutPlan) }

        await store.refresh()

        #expect(store.state == .loaded)
        #expect(store.snapshot?.season == nil)
        #expect(reader.seasonReads == 2)
    }

    @Test("a failed first read fails with nothing held")
    func firstFailure() async throws {
        let reader = ScriptedPlanReader(.init(season: .failure(.transport(.offline))))
        let store = try store(reader)

        await store.load()

        #expect(store.state == .failed(.transport(.offline)))
        #expect(store.snapshot == nil)
    }

    @Test("a failed refresh keeps the plan it could not replace")
    func failedRefreshKeepsPlan() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()
        let held = store.snapshot
        reader.update { $0.calendarFailures = [.transport(.timedOut)] }

        await store.refresh()

        #expect(store.state == .failed(.transport(.timedOut)))
        #expect(store.snapshot == held)

        await store.load()
        #expect(store.state == .loaded, "load retries after a failure")
    }

    @Test("a cancelled read is not a failure")
    func cancelled() async throws {
        let reader = ScriptedPlanReader(.init(season: .failure(.transport(.cancelled))))
        let store = try store(reader)

        await store.load()
        #expect(store.state == .idle)

        reader.update { $0.season = .success(.planWithWeek) }
        await store.load()
        reader.update { $0.season = .failure(.transport(.cancelled)) }
        await store.refresh()
        #expect(store.state == .loaded)
        #expect(store.snapshot != nil)
    }

    @Test("shows loading while a read is under way, and a second refresh waits for that read")
    func loading() async throws {
        let reader = ScriptedPlanReader()
        reader.hold()
        let store = try store(reader)

        let first = Task { await store.refresh() }
        try await Self.untilWaiting(reader, 2)
        #expect(store.state == .loading)
        let second = Task {
            await store.refresh()
            return (reader.waiting, store.state)
        }
        for _ in 0..<Self.patience {
            await Task.yield()
        }

        reader.release()
        let (stillHeld, stateOnReturn) = await second.value
        await first.value
        #expect(stillHeld == 0, "the second refresh returned while the read was still held")
        #expect(stateOnReturn == .loaded)
        #expect(reader.seasonReads == 1)
    }

    @Test("the caller that started a read going away does not cancel it for the others")
    func startingCallerCancelled() async throws {
        let reader = ScriptedPlanReader()
        reader.hold()
        let store = try store(reader)

        let first = Task { await store.refresh() }
        try await Self.untilWaiting(reader, 2)
        let second = Task {
            await store.refresh()
            return store.state
        }
        for _ in 0..<Self.patience {
            await Task.yield()
        }
        first.cancel()
        for _ in 0..<Self.patience {
            await Task.yield()
        }

        reader.release()
        await first.value
        #expect(await second.value == .loaded)
        #expect(store.state == .loaded)
        #expect(store.snapshot != nil)
        #expect(reader.seasonReads == 1)
    }

    @Test("a reset forgets the plan, and a read under way then does not bring it back")
    func reset() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()
        reader.hold()

        let late = Task { await store.refresh() }
        try await Self.untilWaiting(reader, 2)
        store.reset()
        reader.release()
        await late.value

        #expect(store.snapshot == nil)
        #expect(store.state == .idle)
    }

    @Test("when the server's today is in another week, that week is read instead")
    func reanchors() async throws {
        // Sunday 23:30 in Toronto is already Monday on an account kept in UTC.
        let clock = FixedClock(instant: try Date("2026-11-30T04:30:00Z", strategy: .iso8601), zone: Self.toronto)
        let reader = ScriptedPlanReader(.init(today: "2026-11-30"))
        let store = PlanStore(reader: reader, clock: clock)

        await store.load()

        #expect(reader.spans.map(\.first.description) == ["2026-11-23", "2026-11-30"])
        #expect(store.snapshot?.today.description == "2026-11-30")
        #expect(store.snapshot?.calendar.first.description == "2026-11-30")
        #expect(store.snapshot?.calendar.planWeeks == [], "the plan holds no week past the captured one")
        #expect(store.snapshot?.currentWeek == nil)
        #expect(store.state == .loaded)
    }

    @Test("when the re-read's today is in yet another week, that week is read too")
    func reanchorsTwice() async throws {
        // The athlete's midnight passes again between the first read and the re-read.
        let clock = FixedClock(instant: try Date("2026-11-30T04:30:00Z", strategy: .iso8601), zone: Self.toronto)
        let reader = ScriptedPlanReader(.init(today: "2026-12-07", calendarTodays: ["2026-11-30"]))
        let store = PlanStore(reader: reader, clock: clock)

        await store.load()

        #expect(reader.spans.map(\.first.description) == ["2026-11-23", "2026-11-30", "2026-12-07"])
        let snapshot = try #require(store.snapshot)
        #expect(snapshot.today.description == "2026-12-07")
        #expect(snapshot.calendar.first.description == "2026-12-07")
    }

    @Test("a refresh starts from the week of the server's last today")
    func refreshFollowsServer() async throws {
        let clock = FixedClock(instant: try Date("2026-11-30T04:30:00Z", strategy: .iso8601), zone: Self.toronto)
        let reader = ScriptedPlanReader(.init(today: "2026-11-30"))
        let store = PlanStore(reader: reader, clock: clock)
        await store.load()

        await store.refresh()

        #expect(reader.spans.map(\.first.description) == ["2026-11-23", "2026-11-30", "2026-11-30"])
    }
}
