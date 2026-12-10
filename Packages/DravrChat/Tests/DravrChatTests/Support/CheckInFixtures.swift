// ABOUTME: The check-in's wire bodies, written as the server's tests pin them, and the doubles the outbox tests run over.
// ABOUTME: A scripted service answers each call from a queue the test fills; a memory storage stands in for the file.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrPlan
import Foundation
import Synchronization
import Testing

/// Bodies of `crates/pierre-server/src/routes/check_in_answers.rs`, as its module documentation and
/// `tests/it/check_in_answer_test.rs` pin them.
enum CheckInBodies {
    static let stored = """
        {"id":"7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1","date":"2026-11-29","answer":"fatigue",
         "answered_at":"2026-11-29T12:03:00Z","editable_until":"2026-11-29T12:18:00Z",
         "conversation_id":"c1","message_id":"m1","coach_alerted":false}
        """

    static let storedDetailed = """
        {"id":"7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1","date":"2026-11-29","answer":"detailed",
         "detail":{"legs":"heavy","energy":"low","pain":"strong","note":"left calf","pause":"injury"},
         "answered_at":"2026-11-29T12:03:00.250Z","editable_until":"2026-11-29T12:18:00.250Z",
         "conversation_id":"c1","message_id":"m1","coach_alerted":true}
        """

    static let today = """
        {"date":"2026-11-29","answer":null,
         "answered_on_chat":{"channel":"telegram","at":"2026-11-29T12:41:00Z"},
         "pause":{"reason":"travel","since":"2026-11-28"},
         "last_night":{"minutes":432,"ended_at":"2026-11-29T11:02:00Z","source":"garmin",
                       "attribution":"Garmin Forerunner 965"}}
        """

    static let emptyToday =
        #"{"date":"2026-11-29","answer":null,"answered_on_chat":null,"pause":null,"last_night":null}"#

    static let card = """
        {"id":"m1","role":"user","content":"Tired: ease off a little","created_at":"2026-11-29T12:03:00Z",
         "check_in":{"answer_id":"7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1","date":"2026-11-29","answer":"fatigue",
                     "editable_until":"2026-11-29T12:18:00Z"}}
        """

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try WireCoding.makeDecoder().decode(type, from: Data(json.utf8))
    }

    static func stored(editableUntil: Date) throws -> StoredCheckIn {
        var body = try #require(JSONSerialization.jsonObject(with: Data(stored.utf8)) as? [String: Any])
        body["editable_until"] = editableUntil.formatted(.iso8601)
        let data = try JSONSerialization.data(withJSONObject: body)
        return try WireCoding.makeDecoder().decode(StoredCheckIn.self, from: data)
    }
}

/// The check-in routes, scripted.
///
/// A test double. It exists because the outbox's behaviour depends on what the network does
/// between two tries (a refused connection, a 409, a 422), which a test cannot ask of a server.
/// It answers from queues the test fills and records each call. `WireContractTests` holds the
/// bodies it stands for to the live server's, and `LiveCheckInService` is exercised there too.
final class ScriptedCheckInService: CheckInService, Sendable {
    enum Call: Equatable, Sendable {
        case today
        case answer(CheckInAnswer, forDate: CivilDate? = nil)
        case change(String, CheckInAnswer, forDate: CivilDate? = nil)
    }

    private struct State {
        var sends: [Result<StoredCheckIn, APIError>] = []
        var todays: [Result<CheckInToday, APIError>] = []
        var calls: [Call] = []
    }

    private let state = Mutex(State())

    var calls: [Call] { state.withLock { $0.calls } }

    func queueSend(_ result: Result<StoredCheckIn, APIError>) {
        state.withLock { $0.sends.append(result) }
    }

    func queueToday(_ result: Result<CheckInToday, APIError>) {
        state.withLock { $0.todays.append(result) }
    }

    func today() async throws(APIError) -> CheckInToday {
        let next = state.withLock { state -> Result<CheckInToday, APIError>? in
            state.calls.append(.today)
            return state.todays.isEmpty ? nil : state.todays.removeFirst()
        }
        return try (next ?? .failure(.transport(.offline))).get()
    }

    func answer(_ answer: CheckInAnswer, forDate: CivilDate?) async throws(APIError) -> StoredCheckIn {
        try send(.answer(answer, forDate: forDate))
    }

    func change(_ id: String, to answer: CheckInAnswer, forDate: CivilDate?) async throws(APIError) -> StoredCheckIn {
        try send(.change(id, answer, forDate: forDate))
    }

    private func send(_ call: Call) throws(APIError) -> StoredCheckIn {
        let next = state.withLock { state -> Result<StoredCheckIn, APIError>? in
            state.calls.append(call)
            return state.sends.isEmpty ? nil : state.sends.removeFirst()
        }
        return try (next ?? .failure(.transport(.offline))).get()
    }
}

/// Storage in memory, which a second outbox can be built over to stand for a relaunch.
///
/// A test double: the file storage is covered by its own test over a temporary file.
final class MemoryOutboxStorage: CheckInOutboxStorage, Sendable {
    private let kept = Mutex<PendingCheckIn?>(nil)

    var pending: PendingCheckIn? { kept.withLock { $0 } }

    func load() async throws(CheckInStorageError) -> PendingCheckIn? { pending }

    func save(_ pending: PendingCheckIn?) async throws(CheckInStorageError) { kept.withLock { $0 = pending } }
}

/// The server's refusals, as the transport reads them.
extension APIError {
    static func refused(_ status: Int) -> APIError {
        .server(ServerError(status: status, code: .invalidInput, message: "refused"))
    }
}

/// A wall clock a test moves by hand, for the outbox's day check.
///
/// A test double. It exists because the outbox reads the time it queued an answer and the time it
/// sends it, and a test cannot let a midnight pass. It behaves like `Date.now` between moves.
final class HandClock: Sendable {
    private let instant: Mutex<Date>

    init(_ start: Date) {
        instant = Mutex(start)
    }

    var now: Date { instant.withLock { $0 } }

    func move(to date: Date) {
        instant.withLock { $0 = date }
    }
}
