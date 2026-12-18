// ABOUTME: Tests what the check-in store says of the human coach: told of the day's answer, or told once a waiting one goes.
// ABOUTME: Told is the server's `coach_alerted`, never read off the answer's words; the answers go through a real outbox.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrPlan
import Foundation
import Testing

private let athlete = "athlete-1"
private let instant = Date(timeIntervalSince1970: 1_795_000_000)

@MainActor
@Suite("The check-in store and the human coach")
struct CheckInCoachAlertTests {
    private let service = ScriptedCheckInService()
    private let store: CheckInStore

    init() {
        let outbox = CheckInOutbox(service: service, storage: MemoryOutboxStorage(), now: { instant })
        store = CheckInStore(userID: athlete, service: service, outbox: outbox, now: { instant })
    }

    /// The day's answer `answer` as the server holds it, told to the coach or not.
    private static func stored(_ answer: CheckInAnswer, coachAlerted: Bool) throws -> StoredCheckIn {
        StoredCheckIn(
            id: "7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1", date: try #require(CivilDate(year: 2026, month: 11, day: 29)),
            answer: answer, answeredAt: instant, editableUntil: instant.addingTimeInterval(900), conversationID: "c1",
            coachAlerted: coachAlerted)
    }

    private static var strongPain: CheckInAnswer {
        get throws { CheckInAnswer(detail: try CheckInDetail(legs: .normal, energy: .normal, pain: .strong)) }
    }

    @Test("the day's answer says the coach was told when the server stamped it, and no other answer does")
    func toldOfTheDaysAnswer() async throws {
        let told = try CheckInBodies.decode(StoredCheckIn.self, CheckInBodies.storedDetailed)
        service.queueToday(.success(CheckInToday(date: told.date, answer: told)))

        await store.load()

        #expect(store.toldCoach(answerID: told.id))
        #expect(!store.toldCoach(answerID: "an-earlier-day"))
    }

    @Test("an answer whose words alert the coach says nothing when the server told nobody")
    func neverFromTheWords() async throws {
        let untold = try Self.stored(try .tap(.painOrIll), coachAlerted: false)
        service.queueToday(.success(CheckInToday(date: untold.date, answer: untold)))

        await store.load()

        #expect(untold.answer.alertsCoach)
        #expect(!store.toldCoach(answerID: untold.id))
    }

    @Test("nothing is said of the coach before the day is read")
    func unreadDay() {
        #expect(!store.toldCoach(answerID: "7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1"))
    }

    @Test(
        "an answer tells the coach once it goes when it reports pain, an illness or a pause",
        arguments: [
            (CheckInAnswerKind.painOrIll, true), (.fatigue, false), (.planOk, false),
        ])
    func tellsOnceItGoes(kind: CheckInAnswerKind, tells: Bool) async throws {
        service.queueToday(.success(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.emptyToday)))
        await store.load()

        #expect(store.tellsCoach(try .tap(kind)) == tells)
        #expect(store.tellsCoach(try Self.strongPain))
    }

    @Test("an answer that alerts tells nobody again once the coach was told today")
    func toldOnceADay() async throws {
        let told = try Self.stored(try .tap(.painOrIll), coachAlerted: true)
        service.queueToday(.success(CheckInToday(date: told.date, answer: told)))
        await store.load()

        #expect(!store.tellsCoach(try Self.strongPain))
    }

    @Test("an answer that waited while the day was never read reads the day once it is delivered")
    func deliveredReadsAnUnreadDay() async throws {
        // Offline from the start: the day's read fails and the answer waits.
        service.queueSend(.failure(.transport(.offline)))
        await store.load()
        await store.submit(try Self.strongPain)
        #expect(store.today == nil)
        #expect(store.pending.map { store.tellsCoach($0.answer) } == true)

        let told = try Self.stored(try Self.strongPain, coachAlerted: true)
        service.queueSend(.success(told))
        service.queueToday(.success(CheckInToday(date: told.date, answer: told)))
        await store.flush()

        #expect(store.deliveredCount == 1)
        #expect(store.toldCoach(answerID: told.id))
        #expect(service.calls.last == .today)
    }

    @Test("a delivered answer whose day cannot be read again leaves the day unknown")
    func deliveredWithTheDayStillUnread() async throws {
        service.queueSend(.success(try Self.stored(try Self.strongPain, coachAlerted: true)))

        await store.submit(try Self.strongPain)

        #expect(store.deliveredCount == 1)
        #expect(store.today == nil)
        #expect(!store.toldCoach(answerID: "7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1"))
    }
}
