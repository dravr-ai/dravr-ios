// ABOUTME: Tests that an answer which waited past midnight is dropped, because the server files an answer under its day at receipt.
// ABOUTME: The device's clock and the server's day are both scripted; a push about an earlier day never replaces today's answer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrPlan
import Foundation
import Testing

private let athlete = "athlete-1"
private let lateEvening = Date(timeIntervalSince1970: 1_795_996_200)
private let afterMidnight = Date(timeIntervalSince1970: 1_795_997_400)

/// One outbox over doubles, whose clock a test moves, in a UTC calendar so midnight is exact.
private final class Rig: Sendable {
    let service = ScriptedCheckInService()
    let storage = MemoryOutboxStorage()
    let clock = HandClock(lateEvening)
    let outbox: CheckInOutbox

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let clock = clock
        outbox = CheckInOutbox(service: service, storage: storage, now: { clock.now }, calendar: calendar)
    }

    func advance(to instant: Date) {
        clock.move(to: instant)
    }

    /// The server's day as `GET /api/me/check-in/today` answers it, with no answer yet.
    func serverDay(_ date: String) throws -> CheckInToday {
        try CheckInBodies.decode(
            CheckInToday.self,
            #"{"date":"\#(date)","answer":null,"answered_on_chat":null,"pause":null,"last_night":null}"#)
    }
}

@Suite("The check-in outbox across midnight")
struct CheckInOutboxDayTests {
    @Test("an answer queued at 23:50 and flushed at 00:10 is dropped, not filed under the next day")
    func expired() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        #expect(await rig.outbox.submit(try .tap(.planOk), editing: nil, userID: athlete) == .queued)

        rig.advance(to: afterMidnight)
        rig.service.queueToday(.success(try rig.serverDay("2026-11-30")))

        #expect(await rig.outbox.flush(userID: athlete) == .expired)
        #expect(rig.service.calls == [.answer(try .tap(.planOk)), .today])
        #expect(rig.storage.pending == nil)
        #expect(await rig.outbox.pending(for: athlete) == nil)
    }

    @Test("a server still on the answer's day takes it, whatever the device's clock says")
    func serverStillOnTheDay() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        _ = await rig.outbox.submit(try .tap(.fatigue), editing: nil, userID: athlete)

        rig.advance(to: afterMidnight)
        rig.service.queueToday(.success(try rig.serverDay("2026-11-29")))
        let stored = try CheckInBodies.stored(editableUntil: afterMidnight.addingTimeInterval(900))
        rig.service.queueSend(.success(stored))

        #expect(await rig.outbox.flush(userID: athlete) == .delivered(stored))
        #expect(rig.storage.pending == nil)
    }

    @Test("when the server's day cannot be read, the answer waits for the next try")
    func serverDayUnreadable() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        _ = await rig.outbox.submit(try .tap(.fatigue), editing: nil, userID: athlete)

        rig.advance(to: afterMidnight)
        rig.service.queueToday(.failure(.transport(.offline)))

        #expect(await rig.outbox.flush(userID: athlete) == .queued)
        #expect(rig.storage.pending != nil)
    }

    @Test("yesterday's push answered while today's answer waits is dropped, and today's still goes")
    func earlierDayKeepsTheWaitingAnswer() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        #expect(await rig.outbox.submit(try .tap(.planOk), editing: nil, userID: athlete) == .queued)

        let yesterday = try #require(CivilDate("2026-11-28"))
        let outcome = await rig.outbox.submit(try .tap(.fatigue), editing: nil, userID: athlete, forDate: yesterday)

        #expect(outcome == .expired)
        #expect(await rig.outbox.pending(for: athlete)?.answer == (try .tap(.planOk)))
        #expect(rig.storage.pending?.forDate == nil)
        // The waiting answer's day is the device's, so the server's day was asked: offline, the tap
        // is not known to be about today.
        #expect(rig.service.calls == [.answer(try .tap(.planOk)), .today])
    }

    @Test("a push about the next day never changes the earlier day's answer that still waits")
    func laterDayAnswersItsOwnDay() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        _ = await rig.outbox.submit(try .tap(.planOk), editing: "answer-29", userID: athlete)

        rig.advance(to: afterMidnight)
        let today = try #require(CivilDate("2026-11-30"))
        let stored = try CheckInBodies.stored(editableUntil: afterMidnight.addingTimeInterval(900))
        rig.service.queueSend(.success(stored))
        let outcome = await rig.outbox.submit(try .tap(.fatigue), editing: nil, userID: athlete, forDate: today)

        #expect(outcome == .delivered(stored))
        #expect(
            rig.service.calls == [
                .change("answer-29", try .tap(.planOk)), .answer(try .tap(.fatigue), forDate: today),
            ])
    }

    @Test("a push about the server's today replaces an answer the device's clock put on the next day")
    func deviceAheadOfTheAccount() async throws {
        let rig = Rig()
        rig.advance(to: afterMidnight)
        rig.service.queueSend(.failure(.transport(.offline)))
        _ = await rig.outbox.submit(try .tap(.planOk), editing: nil, userID: athlete)

        let accountDay = try #require(CivilDate("2026-11-29"))
        rig.service.queueToday(.success(try rig.serverDay("2026-11-29")))
        let stored = try CheckInBodies.stored(editableUntil: afterMidnight.addingTimeInterval(900))
        rig.service.queueSend(.success(stored))
        let outcome = await rig.outbox.submit(
            try .tap(.fatigue), editing: nil, userID: athlete, forDate: accountDay)

        #expect(outcome == .delivered(stored))
        #expect(
            rig.service.calls == [
                .answer(try .tap(.planOk)), .today, .answer(try .tap(.fatigue), forDate: accountDay),
            ])
    }

    @Test("an answer that waited within its own day is sent with no look at the server's day")
    func sameDay() async throws {
        let rig = Rig()
        rig.service.queueSend(.failure(.transport(.offline)))
        _ = await rig.outbox.submit(try .tap(.fatigue), editing: nil, userID: athlete)

        rig.advance(to: lateEvening.addingTimeInterval(300))
        let stored = try CheckInBodies.stored(editableUntil: afterMidnight)
        rig.service.queueSend(.success(stored))

        #expect(await rig.outbox.flush(userID: athlete) == .delivered(stored))
        #expect(rig.service.calls == [.answer(try .tap(.fatigue)), .answer(try .tap(.fatigue))])
    }
}
