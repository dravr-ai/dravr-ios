// ABOUTME: The wire contract of the check-in: its day, its answer, the change of it, the hour, and the card on a thread row.
// ABOUTME: The scripted bodies (UITests/ScriptedCheckIn.swift) are compared by shape to what the live stack answers.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// The check-in routes of the live stack against the ones the check-in UI tests are scripted on.
extension WireContractTests {
    /// The answer's own keys, as the app decodes a card from a message row.
    private static let cardKeys: Set<String> = ["answer_id", "date", "answer", "editable_until", "coach_alerted"]

    /// The day, the one answer of the day and its change, the hour of the routine, and the card the
    /// answer left on the thread.
    func testCheckInRoutesKeepTheirShape() async throws {
        let base = try baseURL
        // The notice account, whose thread nothing else reads: an answer posts a card row on the
        // personal thread, which the athlete's suite needs absent (the app opens that thread) and
        // the coached athlete's thread contract compares row by row with a script that has none.
        let live = try await LiveSession.signIn(try LiveAccount.of(.notice), at: base)
        let scripted = ScriptedCheckIn(conversationID: "c0a80000-0000-4000-8000-0000000000c1")
        let form: [String: Any] = [
            "answer": "detailed",
            "detail": ["legs": "heavy", "energy": "low", "pain": "light", "note": "stiff", "pause": "travel"],
        ]

        try await assertSameShape(
            scripted.serve, .init("GET", "/api/me/check-in/today"), try await live.get("/api/me/check-in/today"))

        // The stack is seeded afresh for a run, but a run may be repeated on it: an answer already
        // given is changed, not given, and the conflict is the server's own answer to the second.
        let given = try await live.post("/api/me/check-in/answers", json: form)
        let scriptedGiven = ServedRequest("POST", "/api/me/check-in/answers", body: try Self.body(form))
        let answerID: String
        if given.status == 201 {
            try await assertSameShape(scripted.serve, scriptedGiven, given)
            answerID = try XCTUnwrap((given.json as? [String: Any])?["id"] as? String, "The answer has no id.")
        } else {
            XCTAssertEqual(given.status, 409, "The answer was neither given nor refused as a second one.")
            let day = try await live.get("/api/me/check-in/today")
            let held = try XCTUnwrap((day.json as? [String: Any])?["answer"] as? [String: Any], "No answer to change.")
            answerID = try XCTUnwrap(held["id"] as? String, "The answer has no id.")
        }

        // The script holds the answer from here on, as the server does.
        _ = await scripted.serve(scriptedGiven)
        let changed = try await live.put("/api/me/check-in/answers/\(answerID)", json: form)
        XCTAssertTrue([200, 409].contains(changed.status), "The change was refused with HTTP \(changed.status).")
        if changed.status == 200 {
            try await assertSameShape(
                scripted.serve,
                .init("PUT", "/api/me/check-in/answers/\(ScriptedCheckIn.answerID)", body: try Self.body(form)),
                changed)
        }
        try await assertSameShape(
            scripted.serve, .init("GET", "/api/me/check-in/today"), try await live.get("/api/me/check-in/today"))

        let routine = ["cadence": "daily", "local_hour": 7] as [String: Any]
        try await assertSameShape(
            scripted.serve, .init("PUT", "/api/me/check-in", body: try Self.body(routine)),
            try await live.put("/api/me/check-in", json: routine))

        // The thread row the answer posted carries the card the app draws it from.
        let personal = try await live.get("/api/chat/personal")
        let thread = try XCTUnwrap(
            ((personal.json as? [String: Any])?["conversation"] as? [String: Any])?["id"] as? String,
            "The athlete has no personal thread.")
        let page = try await live.get("/api/chat/conversations/\(thread)/messages")
        let messages = try XCTUnwrap((page.json as? [String: Any])?["messages"] as? [[String: Any]], "No rows.")
        let card = try XCTUnwrap(
            messages.compactMap { $0["check_in"] as? [String: Any] }.first, "No row carries the answer's card.")
        XCTAssertTrue(Self.cardKeys.isSubset(of: Set(card.keys)), "The card lacks keys: \(card.keys.sorted())")
    }

    private static func body(_ json: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: json)
    }
}
