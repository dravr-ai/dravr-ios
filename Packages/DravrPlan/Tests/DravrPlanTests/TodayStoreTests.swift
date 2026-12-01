// ABOUTME: Tests the observable Today store: load, revalidation by entity tag, failure that keeps the day, reset.
// ABOUTME: Runs on the main actor against a scripted reader that answers 304 as the server does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Today store")
struct TodayStoreTests {
    private static let toronto = TimeZone(identifier: "America/Toronto") ?? .gmt

    /// Sunday 2026-11-29, 10:00 in Toronto.
    private static func sundayMorning() throws -> FixedClock {
        FixedClock(instant: try Date("2026-11-29T15:00:00Z", strategy: .iso8601), zone: toronto)
    }

    private static func untilWaiting(_ reader: ScriptedPlanReader, _ count: Int) async throws {
        while reader.waiting < count {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    private func store(_ reader: ScriptedPlanReader) throws -> TodayStore {
        TodayStore(reader: reader, clock: try Self.sundayMorning())
    }

    @Test("starts idle with nothing held, and in the device's zone")
    func idle() throws {
        let store = try store(ScriptedPlanReader())
        #expect(store.state == .idle)
        #expect(store.response == nil)
        #expect(store.timeZone == Self.toronto)
    }

    @Test("a load reads the day once and holds it, in the account's zone")
    func load() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)

        await store.load()

        #expect(store.state == .loaded)
        #expect(store.response?.sessions.first?.title == "Threshold run")
        #expect(reader.dayReads == [nil])
        await store.load()
        #expect(reader.dayReads == [nil], "a held answer is not read again by load")
    }

    @Test("a refresh sends the tag it holds, and a 304 keeps the very answer held")
    func revalidates() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()
        let held = store.response

        await store.refresh()

        #expect(reader.dayReads == [nil, "\"rev-1\""])
        #expect(store.response == held)
        #expect(store.state == .loaded)
    }

    @Test("a changed revision replaces the day and its tag")
    func changes() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()

        reader.update { $0.day = TodayFixture.body(revision: "rev-2", sync: TodayFixture.failedSync) }
        await store.refresh()
        await store.refresh()

        #expect(store.response?.revision == "rev-2")
        #expect(store.response?.sync.failure != nil)
        #expect(reader.dayReads == [nil, "\"rev-1\"", "\"rev-2\""])
    }

    @Test("the day turning to tomorrow replaces the answer, the server having chosen it")
    func evening() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()

        reader.update {
            $0.day = TodayFixture.body(revision: "rev-3", shows: "tomorrow", date: "2026-11-30")
        }
        await store.refresh()

        #expect(store.response?.showsTomorrow == true)
        #expect(store.response?.today.description == "2026-11-29")
    }

    @Test("a failed refresh keeps the day it could not replace, and says it failed")
    func failureKeepsTheDay() async throws {
        let reader = ScriptedPlanReader()
        let store = try store(reader)
        await store.load()

        reader.update { $0.dayFailures = [.transport(.offline)] }
        await store.refresh()

        #expect(store.state == .failed(.transport(.offline)))
        #expect(store.response?.revision == "rev-1")
        await store.refresh()
        #expect(store.state == .loaded, "the next read recovers")
    }

    @Test("a first read that fails leaves no day, and a load tries again")
    func firstReadFails() async throws {
        let reader = ScriptedPlanReader()
        reader.update { $0.dayFailures = [.transport(.timedOut)] }
        let store = try store(reader)

        await store.load()
        #expect(store.state == .failed(.transport(.timedOut)))
        #expect(store.response == nil)

        await store.load()
        #expect(store.state == .loaded)
    }

    @Test("a read the system cancelled is no failure")
    func cancelledIsNoFailure() async throws {
        let reader = ScriptedPlanReader()
        reader.update { $0.dayFailures = [.transport(.cancelled)] }
        let store = try store(reader)

        await store.load()

        #expect(store.state == .idle)
        await store.load()
        #expect(store.state == .loaded)
    }

    @Test("a refresh made while a read is under way waits for it instead of starting another")
    func coalesces() async throws {
        let reader = ScriptedPlanReader()
        reader.hold()
        let store = try store(reader)
        let first = Task { await store.refresh() }
        try await Self.untilWaiting(reader, 1)
        let second = Task { await store.refresh() }
        for _ in 0..<100 { await Task.yield() }

        #expect(store.state == .loading)
        #expect(reader.dayReads.count == 1)
        reader.release()
        await first.value
        await second.value

        #expect(reader.dayReads.count == 1)
        #expect(store.state == .loaded)
    }
}
