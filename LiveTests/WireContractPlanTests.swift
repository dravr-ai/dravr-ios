// ABOUTME: The wire contract of the athlete's own plan: a session rewritten, moved and put back, and a stale edit refused.
// ABOUTME: It edits a session it added itself and restores it, which removes it, so the seeded plan is left as it was.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

extension WireContractTests {
    /// The script and the server get the same edits, the script on its own today after the session it holds.
    /// The athlete's edits answer with the plan the script answers with, and an edit naming a session
    /// its place no longer holds is refused in the scripted envelope.
    ///
    /// The session is laid on the last day of the athlete's week, which the seed's plan week holds and
    /// which is never before their today. On that day itself there is no later day of the week to move
    /// from, so the move is asked on the six others.
    @objc
    func testOwnPlanEditsKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.athlete), at: base)
        let scripted = ScriptedAthlete(issuer: base.absoluteString)
        scripted.setPlan(.zoned(.gmt))
        let scriptedToday = ZonedWeek(zone: .gmt, dayOffset: 0).today
        let scriptedPath = "/api/me/plan/days/\(scriptedToday.text)/1"

        let read = try await live.get("/api/me/training-plan")
        let today = try XCTUnwrap((read.json as? [String: Any])?["today"] as? String, "The plan names no today.")
        let sunday = try XCTUnwrap(Self.lastDayOfWeek(from: today), "The athlete's today \(today) is not a date.")
        let laid: [String: Any] = ["day": Self.written(Self.laidWorkout), "origin": "sheet"]
        let added = try await live.post("/api/me/plan/days/\(sunday)/sessions", json: laid)
        try await assertSameShape(
            scripted.answer,
            .init("POST", "/api/me/plan/days/\(scriptedToday.text)/sessions", body: Recorded.encode(laid)), added)
        XCTAssertEqual(added.status, 200, "The session was not added on \(sunday).")
        let position = try XCTUnwrap(
            Self.position(of: Self.laidWorkout, on: sunday, in: added), "The plan does not hold the added session.")
        let path = "/api/me/plan/days/\(sunday)/\(position)"

        try await assertSameShape(
            scripted.answer,
            .init("PUT", "\(scriptedPath)/session", body: Self.edit(Self.laidWorkout, Self.renamed)),
            try await live.put("\(path)/session", json: Self.editBody(Self.laidWorkout, Self.renamed)))
        // The title the edit names is the one just replaced.
        try await assertSameShape(
            scripted.answer,
            .init("PUT", "\(scriptedPath)/session", body: Self.edit(Self.laidWorkout, Self.renamed)),
            try await live.put("\(path)/session", json: Self.editBody(Self.laidWorkout, Self.renamed)))

        let place = try await moveToTodayAndBack(from: sunday, at: position, today: today, as: live)
        let restored = try await live.post(
            "/api/me/plan/days/\(sunday)/\(place)/restore", json: ["expect": Self.expect(Self.renamed)])
        try await assertSameShape(
            scripted.answer,
            .init(
                "POST", "\(scriptedPath)/restore",
                body: try JSONSerialization.data(withJSONObject: ["expect": Self.expect(Self.renamed)])),
            restored)
        XCTAssertNil(
            Self.position(of: Self.renamed, on: sunday, in: restored), "The added session is still on \(sunday).")
    }

    /// Moves the renamed session to the athlete's today and back, and returns its place on `sunday`.
    private func moveToTodayAndBack(
        from sunday: String, at position: Int, today: String, as live: LiveSession
    ) async throws -> Int {
        guard today != sunday else {
            return position
        }
        let moved = try await live.post(
            "/api/me/plan/days/\(sunday)/\(position)/move",
            json: ["expect": Self.expect(Self.renamed), "to_date": today, "origin": "sheet"])
        let there = try XCTUnwrap(
            Self.position(of: Self.renamed, on: today, in: moved), "The session did not move (HTTP \(moved.status)).")
        let back = try await live.post(
            "/api/me/plan/days/\(today)/\(there)/move",
            json: ["expect": Self.expect(Self.renamed), "to_date": sunday, "origin": "undo"])
        return try XCTUnwrap(
            Self.position(of: Self.renamed, on: sunday, in: back), "The move was not undone (HTTP \(back.status)).")
    }

    /// The session the contract lays on the plan, named so a reader of the stack knows its origin.
    private static let laidWorkout = "Wire contract jog, 30 min"
    /// Its title once rewritten.
    private static let renamed = "Wire contract jog, renamed"

    private static func expect(_ workout: String) -> [String: Any] {
        ["sport": "run", "workout": workout]
    }

    private static func written(_ workout: String) -> [String: Any] {
        ["rest": false, "sport": "run", "workout": workout, "duration_min": 30, "intensity": "Z2", "steps": [Any]()]
    }

    private static func editBody(_ expected: String, _ workout: String) -> [String: Any] {
        ["expect": expect(expected), "day": written(workout)]
    }

    private static func edit(_ expected: String, _ workout: String) -> Data {
        Recorded.encode(editBody(expected, workout))
    }

    /// The place among its date's entries of the session titled `workout`, in an own-plan answer.
    private static func position(of workout: String, on date: String, in answer: LiveAnswer) -> Int? {
        let plan = (answer.json as? [String: Any])?["live"] as? [String: Any]
        let days = (plan?["weeks"] as? [[String: Any]] ?? []).flatMap { $0["days"] as? [[String: Any]] ?? [] }
        return days.filter { $0["date"] as? String == date }.firstIndex { $0["workout"] as? String == workout }
    }
}
