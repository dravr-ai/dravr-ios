// ABOUTME: Tests the check-in store: what the screens render from, and how an answer is given, queued and sent again.
// ABOUTME: The network coming back is a stream the test feeds; the answers go through a real outbox over doubles.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrDesign
import DravrPlan
import Foundation
import Testing

private let athlete = "athlete-1"
private let instant = Date(timeIntervalSince1970: 1_795_000_000)

@MainActor
private struct Rig {
    let service = ScriptedCheckInService()
    let storage = MemoryOutboxStorage()
    let outbox: CheckInOutbox
    let store: CheckInStore

    init() {
        outbox = CheckInOutbox(service: service, storage: storage, now: { instant })
        store = CheckInStore(userID: athlete, service: service, outbox: outbox, now: { instant })
    }
}

@MainActor
@Suite("The check-in store")
struct CheckInStoreTests {
    @Test("loading reads the day and shows the night as a fact")
    func load() async throws {
        let rig = Rig()
        rig.service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.today)))

        await rig.store.load()

        #expect(rig.store.today?.lastNight?.minutes == 432)
        #expect(rig.store.pending == nil)
        #expect(rig.store.changeable == nil)
    }

    @Test("the athlete can answer unless the day was answered elsewhere or its answer can no longer change")
    func canAnswer() async throws {
        let open = Rig()
        #expect(open.store.canAnswer)
        open.service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.emptyToday)))
        await open.store.load()
        #expect(open.store.canAnswer)

        let chat = Rig()
        chat.service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.today)))
        await chat.store.load()
        #expect(!chat.store.canAnswer)

        let changeable = Rig()
        let fresh = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(60))
        changeable.service.queueToday(.success(CheckInToday(date: fresh.date, answer: fresh)))
        await changeable.store.load()
        #expect(changeable.store.canAnswer)

        let closed = Rig()
        let old = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(-60))
        closed.service.queueToday(.success(CheckInToday(date: old.date, answer: old)))
        await closed.store.load()
        #expect(!closed.store.canAnswer)
    }

    @Test("an answer given offline shows as pending, and is the one the athlete can still change")
    func pendingShows() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))

        let outcome = await rig.store.submit(try .tap(.fatigue))

        #expect(outcome == .queued)
        #expect(rig.store.pending?.answer == (try .tap(.fatigue)))
        #expect(rig.store.changeable == (try .tap(.fatigue)))
        #expect(rig.store.deliveredCount == 0)
    }

    @Test("a delivered answer counts, fills the day and leaves nothing pending")
    func deliveredFillsTheDay() async throws {
        let rig = Rig()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        rig.service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.emptyToday)))
        rig.service.queueSend(.success(stored))
        await rig.store.load()

        await rig.store.submit(try .tap(.fatigue))

        #expect(rig.store.today?.answer == stored)
        #expect(rig.store.pending == nil)
        #expect(rig.store.deliveredCount == 1)
        #expect(rig.store.changeable == stored.answer)
    }

    @Test("a second answer inside the window is a change of the first")
    func secondIsAChange() async throws {
        let rig = Rig()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        rig.service.queueToday(
            .success(CheckInToday(date: stored.date, answer: stored)))
        rig.service.queueSend(.success(stored))
        await rig.store.load()

        await rig.store.submit(try .tap(.painOrIll))

        #expect(rig.service.calls.last == .change(stored.id, try .tap(.painOrIll)))
    }

    @Test("a refused answer is not queued, and the refusal is shown until the next one")
    func refusal() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.refused(422)))

        await rig.store.submit(try .tap(.fatigue))
        #expect(rig.store.rejection == .refused(422))
        #expect(rig.store.pending == nil)

        rig.service.queueSend(.failure(.transport(.offline)))
        await rig.store.submit(try .tap(.fatigue))
        #expect(rig.store.rejection == nil)
    }

    @Test("a flush asks the outbox even when the store saw nothing waiting, and shows what it finds")
    func flushFindsAnAnswerTheStoreNeverSaw() async throws {
        let rig = Rig()
        // An answer given from a notification action, queued while the store was not made yet.
        rig.service.queueSend(.failure(.transport(.offline)))
        _ = await rig.outbox.submit(try .tap(.fatigue), editing: nil, userID: athlete)
        #expect(rig.store.pending == nil)
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        rig.service.queueSend(.success(stored))

        await rig.store.flush()

        #expect(rig.store.deliveredCount == 1)
        #expect(rig.store.pending == nil)
        #expect(rig.storage.pending == nil)
    }

    @Test("an answer that waited past midnight leaves nothing pending, and the new day is read")
    func expiredAnswer() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let clock = HandClock(Date(timeIntervalSince1970: 1_795_996_200))  // 2026-11-29 23:50 UTC
        let service = ScriptedCheckInService()
        let outbox = CheckInOutbox(
            service: service, storage: MemoryOutboxStorage(), now: { clock.now }, calendar: calendar)
        let store = CheckInStore(userID: athlete, service: service, outbox: outbox)
        service.queueSend(.failure(.transport(.offline)))
        await store.submit(try .tap(.planOk))
        #expect(store.pending != nil)

        clock.move(to: Date(timeIntervalSince1970: 1_795_997_400))  // 00:10 the next day
        let nextDay = #"{"date":"2026-11-30","answer":null,"answered_on_chat":null,"pause":null,"last_night":null}"#
        service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, nextDay)))
        service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, nextDay)))

        await store.flush()

        #expect(store.pending == nil)
        #expect(store.deliveredCount == 0)
        #expect(store.today?.date == CivilDate(year: 2026, month: 11, day: 30))
    }

    @Test("the waiting answer goes when the network comes back")
    func networkReturn() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        await rig.store.submit(try .tap(.planOk))
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        rig.service.queueSend(.success(stored))

        let (statuses, feed) = AsyncStream<NetworkPathStatus>.makeStream()
        let following = Task { await rig.store.follow(statuses) }
        feed.yield(.offline)
        feed.yield(.online)
        feed.finish()
        await following.value
        while rig.store.deliveredCount == 0 {
            await Task.yield()
        }

        #expect(rig.store.pending == nil)
        #expect(rig.storage.pending == nil)
    }
}
