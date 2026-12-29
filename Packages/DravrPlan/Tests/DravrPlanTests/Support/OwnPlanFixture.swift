// ABOUTME: Bodies of the athlete's own-plan routes, built around the captured plan of the coach-plan-thread athlete.
// ABOUTME: Thursday's session can be changed, as a write would have left it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// `GET /api/me/plan`, in the shape `OwnPlanResponse` serializes to
/// (`crates/pierre-server/src/routes/chat/own_plan_dto.rs`), over the captured live plan.
enum OwnPlanFixture {
    /// The plan with `thursday` merged into its Thursday session.
    static func body(thursday: [String: Any] = [:]) throws -> String {
        let captured = try object(try Fixture.capture("planathlete.training-plan"))
        guard var plan = captured["plan"] as? [String: Any], var weeks = plan["weeks"] as? [[String: Any]],
            var days = weeks.first?["days"] as? [[String: Any]],
            let index = days.firstIndex(where: { $0["date"] as? String == DraftFixture.thursday })
        else {
            throw CaptureMissing(name: "planathlete.training-plan weeks[0] Thursday")
        }
        days[index].merge(thursday) { _, changed in changed }
        weeks[0]["days"] = days
        plan["weeks"] = weeks
        let answer: [String: Any] = [
            "today": captured["today"] ?? NSNull(), "live": plan, "draft": NSNull(), "proposed_dates": [String](),
            "proposals": [[String]](),
            "pending_send": [
                "send_available": false, "reason": "no_provider", "destination": NSNull(), "entries": [Any](),
            ] as [String: Any],
        ]
        guard let text = String(bytes: try JSONSerialization.data(withJSONObject: answer), encoding: .utf8) else {
            throw CaptureMissing(name: "a UTF-8 body")
        }
        return text
    }

    /// A JSON object from its text.
    static func object(_ json: String) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            throw CaptureMissing(name: "a JSON object")
        }
        return value
    }
}
