// ABOUTME: Tests the bars of a session's structure chart: every repetition drawn, the work of a set told from its ease.
// ABOUTME: The bars are geometry only; the steps' zones and figures are shown as the plan's words beside the chart.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Testing

@Suite("Session bars")
struct SessionBarsTests {
    private func steps(of session: String) throws -> [PlanStep] {
        try TodayFixture.response(TodayFixture.body(sessions: [session])).sessions[0].steps
    }

    @Test("a set is drawn as many times as it repeats, its first step the work and the rest its ease")
    func intervals() throws {
        let bars = SessionStructure.bars(try steps(of: TodayFixture.session))
        #expect(
            bars == [
                SessionBar(seconds: 900, isWork: false),
                SessionBar(seconds: 480, isWork: true), SessionBar(seconds: 240, isWork: false),
                SessionBar(seconds: 480, isWork: true), SessionBar(seconds: 240, isWork: false),
                SessionBar(seconds: 480, isWork: true), SessionBar(seconds: 240, isWork: false),
                SessionBar(seconds: 600, isWork: false),
            ])
        #expect(
            bars.reduce(0) { $0 + $1.seconds } == SessionStructure.totalSeconds(try steps(of: TodayFixture.session)))
    }

    @Test("a session with no set is steady, so every step is work")
    func steady() throws {
        let steady = TodayFixture.session.replacing(
            try Regex(#"(?s)"steps": \[.*?\}\],\s*"placements""#),
            with:
                #""steps": [{"label": "Easy", "duration_seconds": 2400, "target_zone": "Z2", "repeat": 1}], "placements""#
        )
        #expect(SessionStructure.bars(try steps(of: steady)) == [SessionBar(seconds: 2400, isWork: true)])
    }

    @Test("a step set by distance alone has no length to draw, and a session with no steps has no bars")
    func nothingToDraw() throws {
        let byDistance = TodayFixture.session.replacing(
            try Regex(#"(?s)"steps": \[.*?\}\],\s*"placements""#),
            with:
                #""steps": [{"label": "Run", "duration_seconds": 0, "distance_meters": 5000, "target_zone": "Z2", "repeat": 1}], "placements""#
        )
        #expect(SessionStructure.bars(try steps(of: byDistance)).isEmpty)
        #expect(SessionStructure.bars([]).isEmpty)
    }
}
