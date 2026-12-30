// ABOUTME: The scripted athlete's own-plan routes: each write changes the sessions the plan reads answer from then on.
// ABOUTME: A write naming a session its place no longer holds is refused with session_moved, as the server refuses it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// The sessions of the scripted plan, which the athlete's writes change.
final class ScriptedOwnPlan: Sendable {
    /// One session: the recorded one it is drawn from, and what the athlete made of it.
    struct Session: Equatable, Sendable {
        /// Its day, counted from the real date in the account's zone.
        var dayOffset: Int
        /// The recorded session it is.
        let recorded: String
        /// Its title now.
        var title: String
        var isRest = false
        /// Whether the athlete rewrote it, which « restore » takes back.
        var isEdited = false
        /// Whether the athlete added it, which « restore » removes.
        var isAdded = false

        init(_ recorded: String, dayOffset: Int) {
            self.recorded = recorded
            self.dayOffset = dayOffset
            title = recorded
        }

        /// The entry of a plan read, over the recorded one.
        func day(over recorded: [String: Any], on date: Day, position: Int) -> [String: Any] {
            var entry = recorded
            entry["date"] = date.text
            entry["position"] = position
            entry["workout"] = title
            if isEdited {
                entry["edited"] = ["workout": self.recorded, "rest": false]
            }
            if isAdded {
                entry["added"] = true
            }
            if isRest {
                entry["sport"] = "rest"
                entry["rest"] = true
                entry["intensity"] = ""
                entry["duration_min"] = nil
                entry["steps"] = nil
            }
            return entry
        }
    }

    private let state = Mutex([
        Session(ScriptedAthlete.sessionYesterday, dayOffset: -1), Session(ScriptedAthlete.sessionToday, dayOffset: 0),
        Session(ScriptedAthlete.sessionTomorrow, dayOffset: 1),
    ])

    /// The sessions as they stand.
    var sessions: [Session] {
        state.withLock { $0 }
    }

    /// Adds a session titled `workout` after the ones of the day `dayOffset`, drawn from today's
    /// recorded one.
    func add(_ workout: String, dayOffset: Int) {
        var session = Session(ScriptedAthlete.sessionToday, dayOffset: dayOffset)
        session.title = workout
        session.isAdded = true
        state.withLock { $0.append(session) }
    }

    /// Applies `action` to the session at `position` of the day `dayOffset`, when it is still the one
    /// titled `expected`; `false` when it is not.
    func apply(_ action: String, _ body: [String: Any], dayOffset: Int, position: Int, target: Int?) -> Bool {
        let expected = (body["expect"] as? [String: Any])?["workout"] as? String
        return state.withLock { sessions in
            let places = sessions.indices.filter { sessions[$0].dayOffset == dayOffset }
            guard places.indices.contains(position), sessions[places[position]].title == expected else {
                return false
            }
            let index = places[position]
            switch action {
            case "move":
                var moved = sessions.remove(at: index)
                moved.dayOffset = target ?? dayOffset
                sessions.append(moved)
            case "session":
                let day = body["day"] as? [String: Any] ?? [:]
                let isRest = day["rest"] as? Bool ?? false
                sessions[index].isRest = isRest
                sessions[index].title = isRest ? "Rest" : day["workout"] as? String ?? ""
                sessions[index].isEdited = !sessions[index].isAdded
            case "restore" where sessions[index].isAdded:
                sessions.remove(at: index)
            case "restore":
                sessions[index] = Session(sessions[index].recorded, dayOffset: dayOffset)
            default:
                sessions.remove(at: index)
            }
            return true
        }
    }
}

extension ScriptedAthlete {
    private static let ownPlanPath = "/api/me/plan"
    private static let ownPlanDays = "/api/me/plan/days/"

    /// The athlete's writes to their plan, each answered with the plan after it.
    func ownPlan(_ request: ServedRequest, answer: PlanAnswer, dayOffset: Int) -> ServedResponse? {
        if case .zoned(let zone) = answer, request.method == "GET", request.path == Self.ownPlanPath {
            return ownPlanAnswer(ZonedWeek(zone: zone, dayOffset: dayOffset))
        }
        guard case .zoned(let zone) = answer, request.path.hasPrefix(Self.ownPlanDays) else {
            return nil
        }
        let week = ZonedWeek(zone: zone, dayOffset: dayOffset)
        let parts = request.path.dropFirst(Self.ownPlanDays.count).split(separator: "/").map(String.init)
        guard let day = parts.first.flatMap(Day.init) else {
            return nil
        }
        if parts.count == 2, parts[1] == "sessions" {
            let written = request.json["day"] as? [String: Any]
            ownPlan.add(written?["workout"] as? String ?? "", dayOffset: week.offset(of: day))
            return ownPlanAnswer(week)
        }
        guard parts.count == 3, let position = Int(parts[1]) else {
            return nil
        }
        let target = (request.json["to_date"] as? String).flatMap(Day.init).map(week.offset)
        guard
            ownPlan.apply(
                parts[2], request.json, dayOffset: week.offset(of: day), position: position, target: target)
        else {
            return .json(
                409,
                Recorded.encode([
                    "code": "InvalidInput", "message": "The session you opened has changed",
                    "request_id": "scripted-own-plan", "timestamp": "2026-12-28T12:00:00Z",
                    "details": ["reason": "session_moved"],
                ]))
        }
        return ownPlanAnswer(week)
    }

    /// The plan as the athlete's edits left it.
    private func ownPlanAnswer(_ week: ZonedWeek) -> ServedResponse {
        var plan = Recorded.object("planathlete.training-plan")["plan"] as? [String: Any] ?? [:]
        let monday = week.monday(of: week.today)
        plan["weeks"] = week.weeks(from: monday, through: monday.adding(13), placing: ownPlan.sessions)
        return .json(
            200,
            Recorded.encode([
                "today": week.today.text, "live": plan, "draft": NSNull(), "proposed_dates": [String](),
                "proposals": [[String]](),
                // An account with no calendar to send to, as the seeded athlete's.
                "pending_send": [
                    "send_available": false, "reason": "no_provider", "destination": NSNull(), "entries": [Any](),
                ],
            ]))
    }
}

extension ZonedWeek {
    /// How many days after ``base`` `day` is.
    func offset(of day: Day) -> Int {
        Int((day.date.timeIntervalSince(base.date) / Self.secondsPerDay).rounded())
    }

    /// The length of a day in UTC, which a ``Day`` is dated in.
    private static let secondsPerDay: TimeInterval = 86_400
}
