// ABOUTME: Tests the check-in as Today shows it: waiting, answered with or without its window, given offline, or another day's.
// ABOUTME: The store is the real one over the scripted service and the memory outbox; the Today answers are the server's shape.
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
@Suite("The check-in as Today shows it")
struct CheckInStandingTests {
    private let service = ScriptedCheckInService()
    private let store: CheckInStore

    init() {
        let outbox = CheckInOutbox(service: service, storage: MemoryOutboxStorage(), now: { instant })
        store = CheckInStore(userID: athlete, service: service, outbox: outbox, now: { instant })
    }

    /// `GET /api/me/today` showing `date`, the athlete's today being 2026-11-29; its timeline asks
    /// the check-in.
    private static func response(showing date: String = "2026-11-29") throws -> TodayResponse {
        let shows = date == "2026-11-29" ? "today" : "tomorrow"
        let body = """
            {"revision": "r", "time_zone": "America/Toronto", "today": "2026-11-29",
             "day": {"date": "\(date)", "shows": "\(shows)"}, "has_plan": false, "rest_day": false,
             "sessions": [], "sync": {"as_of": null, "failure": null},
             "timeline": [{"kind": "check_in", "at": "\(date)T13:00:00+00:00", "cadence": "daily", "local_hour": 8}]}
            """
        return try CheckInBodies.decode(TodayResponse.self, body)
    }

    private func load(_ today: CheckInToday) async {
        service.queueToday(.success(today))
        await store.load()
    }

    @Test("before the day is read the check-in waits on the athlete's today, and is not tomorrow's")
    func unreadDay() throws {
        #expect(store.standing(on: try Self.response()) == .waiting)
        #expect(store.standing(on: try Self.response(showing: "2026-11-30")) == nil)
    }

    @Test("a day with no answer waits; the evening's tomorrow is another day's check-in")
    func emptyDay() async throws {
        await load(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.emptyToday))
        #expect(store.standing(on: try Self.response()) == .waiting)
        #expect(store.standing(on: try Self.response(showing: "2026-11-30")) == nil)
    }

    @Test("an answer within its window says when it was given and until when it can change")
    func answeredOpen() async throws {
        let fresh = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(60))
        await load(CheckInToday(date: fresh.date, answer: fresh))
        #expect(
            store.standing(on: try Self.response())
                == .answered(given: fresh.answeredAt, changeableUntil: instant.addingTimeInterval(60)))
    }

    @Test("an answer past its window can no longer change")
    func answeredClosed() async throws {
        let old = try CheckInBodies.stored(editableUntil: instant.addingTimeInterval(-60))
        await load(CheckInToday(date: old.date, answer: old))
        #expect(store.standing(on: try Self.response()) == .answered(given: old.answeredAt, changeableUntil: nil))
    }

    @Test("a check-in answered on a chat app is answered, at the chat's time, and changes there only")
    func answeredOnChat() async throws {
        await load(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.today))
        let given = try #require(store.today?.answeredOnChat?.answeredAt)
        #expect(store.standing(on: try Self.response()) == .answered(given: given, changeableUntil: nil))
    }

    @Test("an answer given offline is answered and not sent, from the moment it was given")
    func unsent() async throws {
        service.queueSend(.failure(.transport(.offline)))
        await store.submit(try .tap(.fatigue))
        #expect(store.standing(on: try Self.response()) == .unsent(given: instant))
    }

    @Test("an answer a notification gave for an earlier day leaves today's check-in waiting")
    func earlierDaysAnswer() async throws {
        await load(try CheckInBodies.decode(CheckInToday.self, CheckInBodies.emptyToday))
        service.queueSend(.failure(.transport(.offline)))
        let yesterday = try #require(CivilDate("2026-11-28"))
        await store.submit(try .tap(.planOk), forDate: yesterday)
        #expect(store.pending?.forDate == yesterday)
        #expect(store.standing(on: try Self.response()) == .waiting)
    }
}
