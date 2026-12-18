// ABOUTME: The scripted athlete's check-in routes: the day's state, the answer and its change, a past day, the hour.
// ABOUTME: Bodies are written field for field as dravr-platform's check_in_answers.rs and check_in.rs write them; WireContractTests compares them to a live server.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// The check-in routes of the scripted server, and what the athlete has answered on them.
///
/// A test steers it: ``setOffline(_:)`` drops the answer routes' connections as a device that lost
/// its network does, and ``answers`` lists each body the app sent.
final class ScriptedCheckIn: Sendable {
    /// The id the one stored answer has.
    static let answerID = "7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1"
    /// Last night as the scripted athlete's source measured it, in minutes.
    static let nightMinutes = 340
    /// How long an answer stays editable, in seconds.
    static let window: TimeInterval = 15 * 60

    private struct State {
        var offline = false
        var stored: [String: Any]?
        var answers: [String] = []
        var routine: (cadence: String, hour: Int)?
        var windowSeconds = ScriptedCheckIn.window
    }

    private let state = Mutex(State())
    private let conversationID: String
    private let coached: Bool

    /// Creates the check-in whose answers post their card into the thread `conversationID`.
    /// `coached` is whether the athlete shares their training with a human coach, whom an answer
    /// reporting pain, an illness or a pause then tells.
    init(conversationID: String, coached: Bool = false) {
        self.conversationID = conversationID
        self.coached = coached
    }

    /// Drops (or answers again) the connections of the routes that give or change an answer.
    func setOffline(_ offline: Bool) {
        state.withLock { $0.offline = offline }
    }

    /// Changes how long the next answer stays editable.
    func setWindow(_ seconds: TimeInterval) {
        state.withLock { $0.windowSeconds = seconds }
    }

    /// The body of every answer the app sent, oldest first, as text.
    var answers: [String] {
        state.withLock { $0.answers }
    }

    /// The routine the app wrote with `PUT /api/me/check-in`, `nil` before it did.
    var routine: (cadence: String, hour: Int)? {
        state.withLock { $0.routine }
    }

    /// The answer the server holds, as its routes serialise it; `nil` before one was given.
    var storedAnswer: [String: Any]? {
        state.withLock { $0.stored }
    }

    /// Answers a check-in route as a router does: anything else is a 404.
    @Sendable func serve(_ request: ServedRequest) async -> ServedResponse {
        answer(request) ?? .json(404, Self.encode(Self.envelope("ResourceNotFound", "not scripted")))
    }

    /// Answers a check-in route, or `nil` for any other request.
    func answer(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/me/check-in/today"):
            return .json(200, Self.encode(today()))
        case ("POST", "/api/me/check-in/answers"):
            return give(request)
        case ("PUT", "/api/me/check-in/answers/\(Self.answerID)"):
            return change(request)
        case ("PUT", "/api/me/check-in"):
            return setRoutine(request)
        case ("GET", "/api/me/check-in"):
            return routineBody().map { .json(200, Self.encode($0)) }
        default:
            return nil
        }
    }

    private func today() -> [String: Any] {
        let stored = state.withLock { $0.stored }
        return [
            "date": Self.day, "answer": stored ?? NSNull(), "answered_on_chat": NSNull(), "pause": NSNull(),
            "last_night": [
                "minutes": Self.nightMinutes, "ended_at": Self.timestamp(Date().addingTimeInterval(-3_600 * 2)),
                "source": "garmin", "attribution": "Garmin Forerunner 965",
            ],
        ]
    }

    private func give(_ request: ServedRequest) -> ServedResponse {
        let outcome = state.withLock { state -> ServedResponse? in
            if state.offline {
                return .drop
            }
            state.answers.append(request.text)
            if let stale = Self.stale(request.json) {
                return stale
            }
            guard state.stored == nil else {
                return .json(409, Self.encode(Self.envelope("ResourceAlreadyExists", "already answered")))
            }
            state.stored = record(request.json, window: state.windowSeconds)
            return nil
        }
        return outcome ?? .json(201, Self.encode(state.withLock { $0.stored } ?? [:]))
    }

    private func change(_ request: ServedRequest) -> ServedResponse {
        let outcome = state.withLock { state -> ServedResponse? in
            if state.offline {
                return .drop
            }
            state.answers.append(request.text)
            if let stale = Self.stale(request.json) {
                return stale
            }
            guard let stored = state.stored else {
                return .json(404, Self.encode(Self.envelope("ResourceNotFound", "no such answer")))
            }
            var changed = record(request.json, window: state.windowSeconds)
            changed["answered_at"] = stored["answered_at"]
            changed["editable_until"] = stored["editable_until"]
            // The coach is told once a day: an answer told of stays stamped through its changes.
            if stored["coach_alerted"] as? Bool == true {
                changed["coach_alerted"] = true
            }
            state.stored = changed
            return nil
        }
        return outcome ?? .json(200, Self.encode(state.withLock { $0.stored } ?? [:]))
    }

    private func setRoutine(_ request: ServedRequest) -> ServedResponse {
        let body = request.json
        state.withLock { state in
            let hour = body["local_hour"] as? Int ?? state.routine?.hour ?? Self.defaultHour
            state.routine = (body["cadence"] as? String ?? "daily", hour)
        }
        return .json(200, Self.encode(routineBody() ?? [:]))
    }

    private func routineBody() -> [String: Any]? {
        state.withLock { $0.routine }.map { ["cadence": $0.cadence, "local_hour": $0.hour] }
    }

    /// The answer as the server stores it, as `AnswerBody` serialises it: told to the coach when
    /// the athlete has one and the answer reports pain, an illness or a pause.
    private func record(_ answer: [String: Any], window: TimeInterval) -> [String: Any] {
        let now = Date()
        var record: [String: Any] = [
            "id": Self.answerID, "date": Self.day, "answer": answer["answer"] ?? "",
            "answered_at": Self.timestamp(now), "editable_until": Self.timestamp(now.addingTimeInterval(window)),
            "conversation_id": conversationID, "message_id": "check-in-card",
            "coach_alerted": coached && Self.alertsCoach(answer),
        ]
        record["detail"] = answer["detail"]
        return record
    }

    /// Whether `answer` tells the human coach, as `CheckInAnswer::alerts_human_coach` decides:
    /// « Douleur ou malade », a strong pain or any pause.
    private static func alertsCoach(_ answer: [String: Any]) -> Bool {
        if answer["answer"] as? String == "pain_or_ill" {
            return true
        }
        guard let detail = answer["detail"] as? [String: Any] else {
            return false
        }
        return detail["pain"] as? String == "strong" || detail["pause"].map { !($0 is NSNull) } == true
    }

    /// The refusal of an answer whose `for_date` is not the athlete's today, as `refuse_stale`
    /// writes it: nothing is stored. `nil` when the body names no day, or today.
    private static func stale(_ answer: [String: Any]) -> ServedResponse? {
        guard let forDate = answer["for_date"] as? String, forDate != day else {
            return nil
        }
        var body = envelope("ResourceLocked", "This check-in was for \(forDate); today's is \(day)")
        body["details"] = ["reason": "stale_check_in", "for_date": forDate, "today": day]
        return .json(409, encode(body))
    }

    private static func encode(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    private static func envelope(_ code: String, _ message: String) -> [String: Any] {
        ["code": code, "message": message, "request_id": "scripted-request", "timestamp": timestamp(Date())]
    }

    private static let defaultHour = 8

    /// The athlete's local day, the scripted account living in UTC.
    private static var day: String {
        Date().formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
    }

    private static func timestamp(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
}
