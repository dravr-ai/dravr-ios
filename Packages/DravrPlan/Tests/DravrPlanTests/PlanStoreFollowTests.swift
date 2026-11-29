// ABOUTME: Tests that the plan store reads again after each notification it follows, and stops with its task.
// ABOUTME: Posts on a private NotificationCenter, the live boundary, so no other test's notification reaches it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Plan store follows notifications")
struct PlanStoreFollowTests {
    private static let foreground = Notification.Name("ai.dravr.tests.foreground")

    /// Posts `name` until `reader` has read the season `count` times. A notification posted before
    /// the store's task has subscribed is lost, so one post alone could race the subscription.
    private static func post(
        _ name: Notification.Name, on center: NotificationCenter, until reader: ScriptedPlanReader, reads count: Int
    ) async throws {
        while reader.seasonReads < count {
            try Task.checkCancellation()
            center.post(name: name, object: nil)
            await Task.yield()
        }
    }

    private func loadedStore() async throws -> (PlanStore, ScriptedPlanReader) {
        let reader = ScriptedPlanReader()
        let clock = FixedClock(instant: try Date("2026-11-28T15:00:00Z", strategy: .iso8601), zone: .gmt)
        let store = PlanStore(reader: reader, clock: clock)
        await store.load()
        return (store, reader)
    }

    @Test("a followed notification reads the plan again", .timeLimit(.minutes(1)))
    func followed() async throws {
        let (store, reader) = try await loadedStore()
        let center = NotificationCenter()
        let following = Task { await store.follow([.NSCalendarDayChanged, Self.foreground], on: center) }
        defer { following.cancel() }

        try await Self.post(.NSCalendarDayChanged, on: center, until: reader, reads: 2)
        await store.refresh()

        #expect(reader.seasonReads >= 2)
        #expect(store.state == .loaded, "the read the notification started settles like any refresh")
    }

    @Test("each followed notification reads the plan again, not only the first", .timeLimit(.minutes(1)))
    func everyTrigger() async throws {
        let (store, reader) = try await loadedStore()
        let center = NotificationCenter()
        let following = Task { await store.follow([.NSCalendarDayChanged, Self.foreground], on: center) }
        defer { following.cancel() }

        try await Self.post(Self.foreground, on: center, until: reader, reads: 2)
        let afterForeground = reader.seasonReads
        try await Self.post(.NSCalendarDayChanged, on: center, until: reader, reads: afterForeground + 1)

        #expect(reader.seasonReads > afterForeground)
    }

    @Test("a notification the store does not follow reads nothing")
    func unfollowed() async throws {
        let (store, reader) = try await loadedStore()
        let center = NotificationCenter()
        let following = Task { await store.follow([Self.foreground], on: center) }
        // Let the follower subscribe, then post a name it was not given.
        for _ in 0..<100 {
            await Task.yield()
        }

        center.post(name: .NSCalendarDayChanged, object: nil)
        for _ in 0..<100 {
            await Task.yield()
        }

        following.cancel()
        await following.value
        #expect(reader.seasonReads == 1)
    }

    @Test("cancelling the following task ends it", .timeLimit(.minutes(1)))
    func cancellation() async throws {
        let (store, _) = try await loadedStore()
        let following = Task { await store.follow([.NSCalendarDayChanged], on: NotificationCenter()) }

        following.cancel()
        await following.value

        #expect(store.state == .loaded)
    }
}
