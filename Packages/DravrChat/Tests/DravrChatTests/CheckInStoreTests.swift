// ABOUTME: Tests the check-in store and the notification's actions: what the screens render, and what each action does.
// ABOUTME: The network coming back is a stream the test feeds; the answers go through a real outbox over doubles.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrDesign
import DravrPlan
import Foundation
import Synchronization
import Testing
import UserNotifications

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

@Suite("The check-in notification's actions")
struct CheckInActionTests {
    private func handler(_ service: ScriptedCheckInService, user: String? = athlete) -> CheckInActionHandler {
        CheckInActionHandler(
            outbox: CheckInOutbox(service: service, storage: MemoryOutboxStorage(), now: { instant }),
            userID: { user })
    }

    @Test("the four actions are the canonical answers, in order, with the plan first")
    func actions() {
        #expect(
            CheckInNotification.Action.allCases.map(\.rawValue) == ["plan_ok", "fatigue", "pain_or_ill", "detailed"])
        #expect(CheckInNotification.Action.allCases.map(\.kind) == CheckInAnswerKind.allCases)
        #expect(CheckInNotification.Action.allCases.filter(\.opensApp) == [.painOrIll, .detailed])
    }

    @Test("the category carries the four actions: the one-tap two answer in the background, the other two open the app")
    func category() {
        let category = CheckInNotification.category { $0.rawValue.uppercased() }

        #expect(category.identifier == "check_in")
        #expect(category.actions.map(\.identifier) == ["plan_ok", "fatigue", "pain_or_ill", "detailed"])
        #expect(category.actions.map(\.title) == ["PLAN_OK", "FATIGUE", "PAIN_OR_ILL", "DETAILED"])
        #expect(category.actions.map { $0.options.contains(.foreground) } == [false, false, true, true])
        #expect(category.actions.allSatisfy { !$0.options.contains(.authenticationRequired) })
    }

    @Test("a one-tap action answers in the background")
    func background() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))

        let result = await handler(service).handle(
            categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "fatigue")

        #expect(result == .answered(.delivered(stored)))
        #expect(service.calls == [.answer(try .tap(.fatigue))])
    }

    @Test("offline, the action is queued and still answers the system")
    func offline() async throws {
        let service = ScriptedCheckInService()
        service.queueSend(.failure(.transport(.offline)))

        let result = await handler(service).handle(
            categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "plan_ok")

        #expect(result == .answered(.queued))
    }

    @Test("« Douleur ou malade » tells the coach at once, then opens the app")
    func pain() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))

        let result = await handler(service).handle(
            categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "pain_or_ill")

        #expect(result == .opensSheet(sent: .delivered(stored)))
        #expect(service.calls == [.answer(try .tap(.painOrIll))])
    }

    @Test("« Je précise… » sends nothing and opens the form")
    func detailed() async {
        let service = ScriptedCheckInService()

        let result = await handler(service).handle(
            categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "detailed")

        #expect(result == .opensSheet(sent: nil))
        #expect(service.calls.isEmpty)
    }

    @Test("an action that arrives before the session is read waits for the athlete, then answers")
    func athleteReadLate() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))
        let restored = CheckInActionHandler(
            outbox: CheckInOutbox(service: service, storage: MemoryOutboxStorage(), now: { instant }),
            userID: {
                try? await Task.sleep(for: .milliseconds(200))
                return athlete
            })

        let result = await restored.handle(
            categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "plan_ok")

        #expect(result == .answered(.delivered(stored)))
        #expect(service.calls == [.answer(try .tap(.planOk))])
    }

    @Test("a screen's own way of giving the answer is the one used, for the athlete the handler read")
    func answersThroughTheGivenWay() async throws {
        let given = Mutex<[String]>([])
        let handler = CheckInActionHandler(
            userID: { athlete },
            submit: { answer, user in
                given.withLock { $0.append("\(user):\(answer.kind.rawValue)") }
                return .queued
            })

        let result = await handler.handle(
            categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "fatigue")

        #expect(result == .answered(.queued))
        #expect(given.withLock { $0 } == ["athlete-1:fatigue"])
    }

    @Test("another category, an unknown action, or nobody signed in is ignored")
    func ignored() async {
        let service = ScriptedCheckInService()

        #expect(await handler(service).handle(categoryIdentifier: "coach", actionIdentifier: "fatigue") == .ignored)
        #expect(
            await handler(service).handle(
                categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "snooze") == .ignored)
        #expect(
            await handler(service, user: nil).handle(
                categoryIdentifier: CheckInNotification.categoryIdentifier, actionIdentifier: "fatigue") == .ignored)
        #expect(service.calls.isEmpty)
    }
}
