// ABOUTME: The scripted athlete's GET /api/me/today, built from the same plan week the calendar read serves.
// ABOUTME: The day shown follows the account's zone, the evening switch and the athlete's turned day, as the server's does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedAthlete {
    /// Today for the plan the account holds: the recorded week's session on the day shown (the
    /// account's today, or the day after it in the evening), placed on Garmin; a rest day; or no
    /// plan at all. A broken answer has no `sync`, so the app cannot read it.
    func today(_ request: ServedRequest, _ current: State) -> ServedResponse? {
        guard request.method == "GET", request.path == ScriptedToday.path else {
            return nil
        }
        let zone: TimeZone
        switch current.plan {
        case .zoned(let given), .rest(let given): zone = given
        case .none, .broken: zone = .gmt
        }
        let week = ZonedWeek(zone: zone, dayOffset: current.dayOffset)
        let shown = current.evening ? week.today.adding(1) : week.today
        let sessions = daySessions(week, shown: shown, for: current.plan)
        var body: [String: Any] = [
            "time_zone": zone.identifier, "today": week.today.text,
            "day": ["date": shown.text, "shows": current.evening ? "tomorrow" : "today"],
            "has_plan": current.plan.hasPlan, "rest_day": current.plan.isRest,
            "sessions": sessions,
            "timeline": timeline(sessions, on: shown, evening: current.evening),
            "sync": ScriptedToday.sync(failed: current.syncFailed, asOf: "\(week.today.text)T13:30:00+00:00"),
        ]
        if case .broken = current.plan {
            body["sync"] = nil
        }
        return ScriptedToday.answer(body, to: request)
    }

    /// The recorded week's sessions that fall on `shown`, as Today words them.
    private func daySessions(_ week: ZonedWeek, shown: Day, for plan: PlanAnswer) -> [[String: Any]] {
        guard plan.hasPlan, !plan.isRest else {
            return []
        }
        let cards = week.weeks(from: shown, through: shown).flatMap { $0["days"] as? [[String: Any]] ?? [] }
            .filter { $0["date"] as? String == shown.text }
        return cards.enumerated().map { index, card in
            let steps = card["steps"] as? [[String: Any]] ?? []
            let stepSeconds = steps.reduce(0) { total, step in
                total + (step["duration_seconds"] as? Int ?? 0) * (step["repeat"] as? Int ?? 1)
            }
            let planned = (card["duration_min"] as? Int).map { $0 * 60 }
            var session = ScriptedToday.thresholdSession(placed: "\(shown.text)T13:42:00+00:00")
            session["position"] = index
            session["title"] = card["workout"]
            session["sport"] = card["sport"]
            session["duration_seconds"] = stepSeconds > 0 ? stepSeconds : planned as Any
            session["intensity"] = card["intensity"]
            session["steps"] = steps
            session["target_zones"] = Self.targetZones(of: steps)
            return session
        }
    }

    /// The zones the steps target, each once in the order they first appear, none empty: the
    /// server's rule.
    private static func targetZones(of steps: [[String: Any]]) -> [String] {
        var zones: [String] = []
        for zone in steps.compactMap({ $0["target_zone"] as? String }) where !zone.isEmpty && !zones.contains(zone) {
            zones.append(zone)
        }
        return zones
    }

    /// What the shown day holds in the server's order: the check-in, the sessions, then the ride; a
    /// day shown in the evening is tomorrow's, which holds no recorded workout.
    private func timeline(_ sessions: [[String: Any]], on shown: Day, evening: Bool) -> [[String: Any]] {
        let checkIn: [String: Any] = [
            "kind": "check_in", "at": "\(shown.text)T13:00:00+00:00", "cadence": "daily", "local_hour": 8,
        ]
        let planned = sessions.map { ["kind": "session", "position": $0["position"] ?? 0] as [String: Any] }
        let recorded = evening ? [] : [ScriptedToday.ride(startingAt: "\(shown.text)T14:05:00+00:00")]
        return [checkIn] + planned + recorded
    }
}

extension ScriptedAthlete.PlanAnswer {
    /// Whether the athlete has a plan to say anything about the day.
    fileprivate var hasPlan: Bool {
        switch self {
        case .zoned, .rest, .broken: true
        case .none: false
        }
    }

    /// Whether the plan keeps the day free.
    fileprivate var isRest: Bool {
        if case .rest = self {
            return true
        }
        return false
    }
}
