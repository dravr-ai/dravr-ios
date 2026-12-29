// ABOUTME: Tests what the athlete's typed words save as: when a session can be saved, and what of it is kept.
// ABOUTME: A session with steps keeps them and states no length, which the server takes from the steps.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@Suite("Session draft")
struct SessionDraftTests {
    private func session(_ changes: [String: Any]) throws -> PlanDay {
        let plan = try Fixture.decode(OwnPlan.self, from: try OwnPlanFixture.body(thursday: changes))
        let thursday = try #require(CivilDate(DraftFixture.thursday))
        return try #require(plan.sessions(on: thursday).first)
    }

    @Test("a changed title, length and intensity save, trimmed")
    func saves() throws {
        var draft = SessionDraft(try session(["steps": [Any]()]))
        #expect(draft.written == nil)

        draft.title = " Easy run "
        draft.minutes = "30"
        draft.intensity = "Z1"

        #expect(
            draft.written == .session(sport: "run", workout: "Easy run", durationMinutes: 30, intensity: "Z1"))
    }

    @Test(
        "a blank title or a length that is no whole number of minutes does not save", arguments: ["", "0", "-5", "1h"])
    func refuses(minutes: String) throws {
        var draft = SessionDraft(try session(["steps": [Any]()]))
        draft.minutes = minutes
        #expect(draft.written == nil)

        draft.minutes = "30"
        draft.title = "  "
        #expect(draft.written == nil)
    }

    @Test("a session with steps keeps them and states no length")
    func keepsSteps() throws {
        let step: [String: Any] = ["label": "Run", "duration_seconds": 2400, "target_zone": "Z2", "repeat": 1]
        let session = try session(["steps": [step]])
        var draft = SessionDraft(session)
        #expect(!draft.statesLength)

        draft.title = "Relaxed run"

        let written = try #require(draft.written)
        let body = try OwnPlanFixture.object(String(bytes: try JSONEncoder().encode(written), encoding: .utf8) ?? "")
        #expect(body["duration_min"] == nil)
        let steps = try #require(body["steps"] as? [[String: Any]])
        #expect(steps.count == 1)
        #expect(steps.first?["duration_seconds"] as? Int == 2400)
        #expect(steps.first?["target_zone"] as? String == "Z2")
        #expect(steps.first?["repeat"] as? Int == 1)
    }
}
