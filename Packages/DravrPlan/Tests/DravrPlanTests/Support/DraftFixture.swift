// ABOUTME: Bodies of the coach's subject-plan routes, built around the captured plan of the coach-plan-thread athlete.
// ABOUTME: The draft rewrites Thursday and adds Friday; the shapes are the server's, and the live wire contract holds them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The coach's read of the captured athlete's plan, in the shape `SubjectPlanResponse` serializes
/// to (`crates/pierre-server/src/routes/chat/dto.rs`).
///
/// `live` is the captured card (`planathlete.training-plan`). The draft is that card with its
/// Thursday, 2026-11-26, rewritten to ``thresholdWorkout`` and a session added on Friday, so the
/// dates the server would propose are those two. `LiveTests/WireContractCoachTests.swift` holds
/// the scripted coach's subject-plan bodies to a live server's; these follow the same shape.
enum DraftFixture {
    static let athleteID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a105"
    static let athleteName = "Léa"
    static let thursday = "2026-11-26"
    static let friday = "2026-11-27"
    static let thresholdWorkout = "Threshold 3 × 8 min"
    static let addedWorkout = "Easy run, 30 min"
    /// What the captured live plan holds on Thursday.
    static let plannedThursday = "Easy run, 40 min"

    /// A read with the draft open, proposing Thursday and Friday unless `proposed` says otherwise.
    static func open(
        proposed: [String] = [thursday, friday], conflicts: [String] = [], seasonRelaid: Bool = false
    ) throws -> String {
        try body(
            draft: try draft(), proposed: proposed,
            state: [
                "draft_id": "draft-1", "updated_at": "2026-11-28T08:42:00Z",
                "conflicts": conflicts.map { ["week_start": $0, "reason": "athlete_changed_week"] },
                "season_relaid": seasonRelaid,
            ])
    }

    /// A read with no draft open.
    static func closed() throws -> String {
        try body(draft: nil, proposed: [], state: nil)
    }

    /// The 200 of a publish, with the calendar push the athlete's setup allowed.
    static func published(push: [String: Any] = notPushed("no_calendar")) throws -> String {
        try text([
            "plan_id": "plan-2", "superseded_plan_id": NSNull(), "athlete_notified": true,
            "posted_in_room": true, "calendar_push": push,
        ])
    }

    /// A push a gate refused, by its code.
    static func notPushed(_ reason: String) -> [String: Any] {
        ["status": "not_pushed", "reason": reason, "message": "Not written"]
    }

    /// A push that ran, leaving `skipped` entries alone.
    static func pushed(skipped: Int = 0) -> [String: Any] {
        let entry: [String: Any] = ["date": thursday, "name": thresholdWorkout]
        return [
            "status": "pushed",
            "report": [
                "provider": "intervals_icu", "created": 2, "updated": 0, "removed": 0,
                "skipped": Array(repeating: entry, count: skipped), "failed": [Any](),
            ] as [String: Any],
        ]
    }

    /// The 409 of a publish the athlete's own changes refused, as the server writes it: no `code`.
    static func conflict(weeks: [String]) throws -> String {
        try text([
            "error_code": "plan_publish_conflict", "message": "Léa's plan changed under this draft",
            "details": ["reason": "plan_publish_conflict"],
            "conflicts": weeks.map { ["week_start": $0, "reason": "athlete_changed_week"] }, "season_relaid": false,
        ])
    }

    /// A refusal in the API's error envelope, naming `reason`.
    static func refusal(code: String, reason: String) throws -> String {
        try text([
            "code": code, "message": "refused", "details": ["reason": reason], "request_id": "req-draft",
            "timestamp": "2026-11-28T08:45:00Z",
        ])
    }

    private static func body(draft: [String: Any]?, proposed: [String], state: [String: Any]?) throws -> String {
        let live = try object(try Fixture.capture("planathlete.training-plan"))
        return try text([
            "athlete": ["user_id": athleteID, "display_name": athleteName],
            "today": live["today"] ?? NSNull(),
            "live": live["plan"] ?? NSNull(),
            "draft": draft ?? NSNull(),
            "draft_state": state ?? NSNull(),
            "proposed_dates": proposed,
        ])
    }

    /// The captured card with Thursday rewritten and a Friday session added.
    private static func draft() throws -> [String: Any] {
        let live = try object(try Fixture.capture("planathlete.training-plan"))
        guard var plan = live["plan"] as? [String: Any], var weeks = plan["weeks"] as? [[String: Any]],
            var days = weeks.first?["days"] as? [[String: Any]],
            let thursdayIndex = days.firstIndex(where: { $0["date"] as? String == thursday })
        else {
            throw CaptureMissing(name: "planathlete.training-plan weeks[0] Thursday")
        }
        days[thursdayIndex]["workout"] = thresholdWorkout
        days[thursdayIndex]["intensity"] = "3x8min @ threshold"
        days.insert(
            [
                "date": friday, "sport": "run", "workout": addedWorkout, "duration_min": 30, "intensity": "Z1",
                "rest": false, "position": 0, "added": true,
            ], at: thursdayIndex + 1)
        weeks[0]["days"] = days
        plan["weeks"] = weeks
        return plan
    }

    private static func object(_ json: String) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            throw CaptureMissing(name: "a JSON object")
        }
        return value
    }

    private static func text(_ value: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        guard let text = String(bytes: data, encoding: .utf8) else {
            throw CaptureMissing(name: "a UTF-8 body")
        }
        return text
    }
}
