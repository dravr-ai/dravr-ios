// ABOUTME: Tests the outbox: an answer kept before it is sent, sent again after a relaunch, replaced by a newer tap.
// ABOUTME: Covers what a conflict, a refusal, an outage and another account's leftovers each do to the waiting answer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Testing

private let athlete = "athlete-1"
private let instant = Date(timeIntervalSince1970: 1_795_000_000)

private func outbox(
    _ service: ScriptedCheckInService, _ storage: MemoryOutboxStorage = MemoryOutboxStorage()
) -> CheckInOutbox {
    CheckInOutbox(service: service, storage: storage, now: { instant })
}

@Suite("The check-in outbox")
struct CheckInOutboxTests {
    @Test("an answer sent online is delivered and nothing is left to send")
    func delivered() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))

        let outcome = await outbox(service, storage).submit(try .tap(.fatigue), editing: nil, userID: athlete)

        #expect(outcome == .delivered(stored))
        #expect(service.calls == [.answer(try .tap(.fatigue))])
        #expect(storage.pending == nil)
    }

    @Test("offline, the answer is kept on disk, says it is queued and goes after a relaunch")
    func queuedThenSentAfterRelaunch() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        service.queueSend(.failure(.transport(.offline)))

        let first = outbox(service, storage)
        #expect(await first.submit(try .tap(.planOk), editing: nil, userID: athlete) == .queued)
        #expect(storage.pending?.answer == (try .tap(.planOk)))
        #expect(await first.pending(for: athlete)?.answer == (try .tap(.planOk)))

        // A new outbox over the same storage is the app launched again.
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))
        let relaunched = outbox(service, storage)
        #expect(await relaunched.pending(for: athlete)?.answer == (try .tap(.planOk)))
        #expect(await relaunched.flush(userID: athlete) == .delivered(stored))
        #expect(storage.pending == nil)
    }

    @Test("a newer tap replaces the one still waiting, and a queued first answer stays a first one")
    func replacement() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        service.queueSend(.failure(.transport(.timedOut)))
        let box = outbox(service, storage)
        _ = await box.submit(try .tap(.planOk), editing: nil, userID: athlete)

        service.queueSend(.failure(.transport(.offline)))
        _ = await box.submit(try .tap(.fatigue), editing: "ignored", userID: athlete)

        #expect(storage.pending?.answer == (try .tap(.fatigue)))
        #expect(storage.pending?.editing == nil)
    }

    @Test("a change of an answer the server holds is sent as a change")
    func change() async throws {
        let service = ScriptedCheckInService()
        let stored = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(900))
        service.queueSend(.success(stored))

        let outcome = await outbox(service).submit(try .tap(.painOrIll), editing: stored.id, userID: athlete)

        #expect(outcome == .delivered(stored))
        #expect(service.calls == [.change(stored.id, try .tap(.painOrIll))])
    }

    @Test("a conflict inside the window changes the answer the day already has: the latest tap wins")
    func conflictInsideWindow() async throws {
        let service = ScriptedCheckInService()
        let existing = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(300))
        service.queueSend(.failure(.refused(409)))
        service.queueToday(.success(CheckInToday(date: existing.date, answer: existing)))
        service.queueSend(.success(existing))

        let outcome = await outbox(service).submit(try .tap(.painOrIll), editing: nil, userID: athlete)

        #expect(outcome == .delivered(existing))
        #expect(service.calls == [.answer(try .tap(.painOrIll)), .today, .change(existing.id, try .tap(.painOrIll))])
    }

    @Test("a conflict after the window leaves the day's answer as it stands and drops the waiting one")
    func conflictAfterWindow() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        let existing = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(-1))
        service.queueSend(.failure(.refused(409)))
        service.queueToday(.success(CheckInToday(date: existing.date, answer: existing)))

        let outcome = await outbox(service, storage).submit(try .tap(.fatigue), editing: nil, userID: athlete)

        #expect(outcome == .settled(existing))
        #expect(storage.pending == nil)
    }

    @Test("an answer the server refuses is dropped, and says why")
    func rejected() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        service.queueSend(.failure(.refused(422)))

        let outcome = await outbox(service, storage).submit(try .tap(.fatigue), editing: nil, userID: athlete)

        #expect(outcome == .rejected(.refused(422)))
        #expect(storage.pending == nil)
    }

    @Test("an outage of the server keeps the answer for the next try")
    func serverOutage() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        service.queueSend(.failure(.refused(503)))

        #expect(await outbox(service, storage).submit(try .tap(.fatigue), editing: nil, userID: athlete) == .queued)
        #expect(storage.pending != nil)
    }

    @Test("a refresh refused in front of the send keeps the answer for when the session is renewed")
    func tokenRefusal() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        service.queueSend(
            .failure(.oauth(OAuthError(status: 400, code: .accessDenied, reason: .accountSuspended))))

        #expect(await outbox(service, storage).submit(try .tap(.fatigue), editing: nil, userID: athlete) == .queued)
        #expect(storage.pending != nil)
    }

    @Test(
        "a 403 for the account's standing keeps the answer, as a refused refresh does",
        arguments: [ServerErrorCode.accountSuspended, .accountPending, .legalAcceptanceRequired])
    func standingRefusal(code: ServerErrorCode) async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        service.queueSend(.failure(.server(ServerError(status: 403, code: code, message: "m"))))

        #expect(await outbox(service, storage).submit(try .tap(.fatigue), editing: nil, userID: athlete) == .queued)
        #expect(storage.pending != nil)
    }

    @Test("another account's leftover is dropped, never sent as this athlete's")
    func otherAccount() async throws {
        let service = ScriptedCheckInService()
        let storage = MemoryOutboxStorage()
        try await storage.save(
            PendingCheckIn(userID: "someone-else", answer: .tap(.fatigue), editing: nil, queuedAt: instant))

        let box = outbox(service, storage)
        #expect(await box.pending(for: athlete) == nil)
        #expect(await box.flush(userID: athlete) == nil)
        #expect(service.calls.isEmpty)
        #expect(storage.pending == nil)
    }

    @Test("the file storage keeps one answer across instances and forgets it on request")
    func fileStorage() async throws {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "check-in-\(UUID().uuidString)/outbox.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let pending = PendingCheckIn(userID: athlete, answer: try .tap(.planOk), editing: "id", queuedAt: instant)

        try await FileCheckInOutboxStorage(url: url).save(pending)
        #expect(try await FileCheckInOutboxStorage(url: url).load() == pending)
        try await FileCheckInOutboxStorage(url: url).save(nil)
        #expect(try await FileCheckInOutboxStorage(url: url).load() == nil)
    }
}
