// ABOUTME: The wire contract of push: the device routes, the notification door, a check-in answered for a past day.
// ABOUTME: The scripted bodies (UITests/ScriptedPush.swift, ScriptedDoor.swift, ScriptedCheckIn.swift) are compared to the live stack's.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// The push routes of the live stack against the ones the UI tests are scripted on.
extension WireContractTests {
    /// The live suite's install: a fixed id, so a repeated run updates its own row.
    private static let installation = "5F0C8E1A-2B3C-4D5E-8F90-0000000000A1"
    /// A token of APNs' size: 32 bytes, as hex. The server stores it; nothing is pushed to it.
    private static let token = String(repeating: "0a1b2c3d", count: 8)

    /// The device's put, a refused put, and the delete of sign-out, as the iOS app's own session.
    func testDeviceRoutesKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.notice), at: base)
        let scripted = ScriptedPush()
        let path = ScriptedPush.prefix + Self.installation
        let device: [String: Any] = [
            "token": Self.token, "environment": "sandbox", "bundle_id": ScriptedPush.bundleID, "alerts_allowed": true,
        ]

        try await assertSameShape(
            scripted.serve, .init("PUT", path, body: try Self.json(device)), try await live.put(path, json: device))

        var wrongBundle = device
        wrongBundle["bundle_id"] = "com.example.other"
        let refused = try await live.put(path, json: wrongBundle)
        XCTAssertEqual(
            ((refused.json as? [String: Any])?["details"] as? [String: Any])?["reason"] as? String, "invalid_device",
            "Another app's bundle id was not refused invalid_device (HTTP \(refused.status)).")
        try await assertSameShape(scripted.serve, .init("PUT", path, body: try Self.json(wrongBundle)), refused)

        try await assertSameShape(scripted.serve, .init("DELETE", path), try await live.delete(path))
        // A second delete reads the same, as a retried sign-out does.
        try await assertSameShape(scripted.serve, .init("DELETE", path), try await live.delete(path))
    }

    /// Where the person is told. The live account may link no chat app, so the app is the door
    /// written, the one the server takes from everybody, and the fields are compared by name.
    func testTheNotificationDoorKeepsItsShape() async throws {
        let live = try await LiveSession.signIn(try LiveAccount.of(.notice), at: try baseURL)
        let scripted = ScriptedDoor()
        guard case .json(_, let body) = await scripted.serve(.init("GET", ScriptedDoor.path)) else {
            return XCTFail("The script answers no door.")
        }
        let twin = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])

        let read = try await live.get(ScriptedDoor.path)
        let served = try XCTUnwrap(read.json as? [String: Any], "The door is no object (HTTP \(read.status)).")
        XCTAssertEqual(Set(served.keys), Set(twin.keys), "The door's fields differ from the scripted ones.")

        let written = try await live.put(ScriptedDoor.path, json: ["door": "app"])
        XCTAssertEqual(written.status, 200)
        XCTAssertEqual((written.json as? [String: Any])?["door"] as? String, "app")
    }

    /// An answer a check-in push asked about yesterday is refused, naming both days.
    func testAStaleCheckInAnswerKeepsItsShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.notice), at: base)
        let scripted = ScriptedCheckIn(conversationID: "c0a80000-0000-4000-8000-0000000000c1")
        let today = try await live.get("/api/me/check-in/today")
        let day = try XCTUnwrap((today.json as? [String: Any])?["date"] as? String, "The day has no date.")
        let yesterday = try Self.dayBefore(day)
        let answer: [String: Any] = ["answer": "plan_ok", "for_date": yesterday]

        let refused = try await live.post("/api/me/check-in/answers", json: answer)

        let details = (refused.json as? [String: Any])?["details"] as? [String: Any]
        XCTAssertEqual(refused.status, 409, "An answer for \(yesterday) was not refused.")
        XCTAssertEqual(details?["reason"] as? String, "stale_check_in")
        XCTAssertEqual(details?["for_date"] as? String, yesterday)
        XCTAssertEqual(details?["today"] as? String, day)
        // The script's day is the runner's UTC day; the shape is compared on a day before it.
        let scriptedDay = Date().formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
        let scriptedAnswer: [String: Any] = ["answer": "plan_ok", "for_date": try Self.dayBefore(scriptedDay)]
        try await assertSameShape(
            scripted.serve, .init("POST", "/api/me/check-in/answers", body: try Self.json(scriptedAnswer)), refused)
    }

    private static func json(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    /// The civil day before `day` (`YYYY-MM-DD`).
    private static func dayBefore(_ day: String) throws -> String {
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
        let date = try style.parse(day)
        return date.addingTimeInterval(-86_400).formatted(style)
    }
}
