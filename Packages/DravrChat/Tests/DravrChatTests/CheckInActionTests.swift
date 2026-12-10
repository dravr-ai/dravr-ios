// ABOUTME: Tests the check-in notification's actions: what each tap does, the day it answers, and a phone still locked.
// ABOUTME: The answers go through a real outbox over the scripted service, as a launch for an action does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrPlan
import Foundation
import Synchronization
import Testing
import UserNotifications

private let athlete = "athlete-1"
private let instant = Date(timeIntervalSince1970: 1_795_000_000)
private let pushedDay = "2026-11-29"

/// A tap on the check-in notification, carrying the day its push asked about.
private func tap(_ choice: NotificationTap.Choice, category: String = CheckInNotification.categoryIdentifier)
    -> NotificationTap
{
    NotificationTap(
        category: category, choice: choice,
        routing: PushRouting(fields: [
            "v": "1", "notification_id": "n-1", "event": "check_in", "screen": "coach", "action": "chat", "id": "c1",
            "check_in_date": pushedDay,
        ]))
}

@Suite("The check-in notification's actions")
struct CheckInActionTests {
    private func handler(
        _ service: ScriptedCheckInService, actor: CheckInActor = .athlete(athlete)
    ) -> CheckInActionHandler {
        CheckInActionHandler(
            outbox: CheckInOutbox(service: service, storage: MemoryOutboxStorage(), now: { instant }),
            actor: { actor })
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

    @Test("a one-tap action answers in the background, for the day the push asked about")
    func background() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))

        let result = await handler(service).handle(tap(.button("fatigue")))

        #expect(result == .answered(.delivered(stored)))
        #expect(service.calls == [.answer(try .tap(.fatigue), forDate: CivilDate(pushedDay))])
    }

    @Test("a day that is no longer today is refused by the server, and the answer is dropped, never reconciled")
    func staleDay() async throws {
        let service = ScriptedCheckInService()
        service.queueSend(
            .failure(
                .server(
                    ServerError(
                        status: 409, code: ServerErrorCode(rawValue: "ResourceLocked"), message: "stale",
                        reason: CheckInStaleness.reason))))
        let storage = MemoryOutboxStorage()
        let actions = CheckInActionHandler(
            outbox: CheckInOutbox(service: service, storage: storage, now: { instant }), actor: { .athlete(athlete) })

        let result = await actions.handle(tap(.button("plan_ok")))

        #expect(result == .answered(.expired))
        #expect(service.calls == [.answer(try .tap(.planOk), forDate: CivilDate(pushedDay))])
        #expect(storage.pending == nil)
    }

    @Test("offline, the action is queued with its day and still answers the system")
    func offline() async throws {
        let service = ScriptedCheckInService()
        service.queueSend(.failure(.transport(.offline)))
        let storage = MemoryOutboxStorage()
        let actions = CheckInActionHandler(
            outbox: CheckInOutbox(service: service, storage: storage, now: { instant }), actor: { .athlete(athlete) })

        let result = await actions.handle(tap(.button("plan_ok")))

        #expect(result == .answered(.queued))
        #expect(storage.pending?.forDate == CivilDate(pushedDay))
    }

    @Test("« Douleur ou malade » tells the coach at once, then opens the app")
    func pain() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))

        let result = await handler(service).handle(tap(.button("pain_or_ill")))

        #expect(result == .opensSheet(sent: .delivered(stored)))
        #expect(service.calls == [.answer(try .tap(.painOrIll), forDate: CivilDate(pushedDay))])
    }

    @Test("« Je précise… » sends nothing and opens the sheet")
    func opensSheet() async {
        let service = ScriptedCheckInService()

        #expect(await handler(service).handle(tap(.button("detailed"))) == .opensSheet(sent: nil))
        #expect(service.calls.isEmpty)
    }

    @Test("before the first unlock after a restart, a background answer is not sent and says so")
    func storageUnavailable() async {
        let service = ScriptedCheckInService()

        let result = await handler(service, actor: .storageUnavailable).handle(tap(.button("plan_ok")))

        #expect(result == .storageUnavailable)
        #expect(service.calls.isEmpty)
    }

    @Test("an action that arrives before the session is read waits for the athlete, then answers")
    func athleteReadLate() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))
        let restored = CheckInActionHandler(
            outbox: CheckInOutbox(service: service, storage: MemoryOutboxStorage(), now: { instant }),
            actor: {
                try? await Task.sleep(for: .milliseconds(200))
                return .athlete(athlete)
            })

        let result = await restored.handle(tap(.button("plan_ok")))

        #expect(result == .answered(.delivered(stored)))
        #expect(service.calls == [.answer(try .tap(.planOk), forDate: CivilDate(pushedDay))])
    }

    @Test("a screen's own way of giving the answer is the one used, for the athlete and the day")
    func answersThroughTheGivenWay() async {
        let given = Mutex<[String]>([])
        let handler = CheckInActionHandler(
            actor: { .athlete(athlete) },
            submit: { answer, user, day in
                given.withLock { $0.append("\(user):\(answer.kind.rawValue):\(day?.description ?? "today")") }
                return .queued
            })

        let result = await handler.handle(tap(.button("fatigue")))

        #expect(result == .answered(.queued))
        #expect(given.withLock { $0 } == ["athlete-1:fatigue:2026-11-29"])
    }

    @Test("a push with no day answers today")
    func noDay() async throws {
        let service = ScriptedCheckInService()
        service.queueSend(.failure(.transport(.offline)))
        let plain = NotificationTap(
            category: CheckInNotification.categoryIdentifier, choice: .button("fatigue"), routing: nil)

        _ = await handler(service).handle(plain)

        #expect(service.calls == [.answer(try .tap(.fatigue), forDate: nil)])
    }

    @Test("a push naming a day this build cannot read answers nothing, never today in its place")
    func unreadableDay() async throws {
        let service = ScriptedCheckInService()
        let garbled = NotificationTap(
            category: CheckInNotification.categoryIdentifier, choice: .button("plan_ok"),
            routing: PushRouting(fields: [
                "v": "1", "notification_id": "n-1", "event": "check_in", "check_in_date": "29/11/2026",
            ]))

        #expect(await handler(service).handle(garbled) == .ignored)
        #expect(service.calls.isEmpty)
    }

    @Test("another category, an unknown action, a tap or a dismiss that is no action, or nobody signed in is ignored")
    func ignored() async {
        let service = ScriptedCheckInService()

        #expect(await handler(service).handle(tap(.button("fatigue"), category: "coach_decision")) == .ignored)
        #expect(await handler(service).handle(tap(.button("snooze"))) == .ignored)
        #expect(await handler(service).handle(tap(.open)) == .ignored)
        #expect(await handler(service).handle(tap(.dismiss)) == .ignored)
        #expect(await handler(service, actor: .nobody).handle(tap(.button("fatigue"))) == .ignored)
        #expect(service.calls.isEmpty)
    }
}
