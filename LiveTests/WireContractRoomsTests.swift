// ABOUTME: The wire contract of the room home opens for a member: their groups, the room opened, the list holding it.
// ABOUTME: ScriptedAthlete's answers to those three routes are compared by shape with the server's to a seeded member.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

extension WireContractTests {
    /// A member's groups (`GET /api/groups/mine`), their room in one opened (`POST
    /// /api/chat/groups/{id}/room`) and the list that then holds it, as the scripted athlete of
    /// `RoomsUITests` serves them, against the seeded coached athlete. Not the MEMBER account: the
    /// contract runs first, and `LiveRoomsTests` proves home opens MEMBER's room itself.
    ///
    /// The server answers 201 for a room it opens now and 200 for one already held. The scripted
    /// athlete answers the same way, so it is asked once more first when the live room was held.
    @objc
    func testMemberRoomRoutesKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.coached), at: base)
        let athlete = ScriptedAthlete(home: .unfiledRoom, issuer: base.absoluteString)

        let mine = try await live.get("/api/groups/mine")
        try await assertSameShape(athlete.answer, .init("GET", "/api/groups/mine"), mine)
        let groups = (mine.json as? [String: Any])?["groups"] as? [[String: Any]] ?? []
        let groupID = try XCTUnwrap(
            groups.first { $0["role"] as? String == "member" }?["id"] as? String,
            "The seeded coached athlete is in no group, so the room's shape cannot be compared.")

        let opening = ServedRequest("POST", "/api/chat/groups/\(ScriptedAthlete.coachedGroupID)/room")
        let room = try await live.post("/api/chat/groups/\(groupID)/room", json: [:])
        if room.status == Self.heldStatus {
            _ = await athlete.answer(opening)
        }
        try await assertSameShape(athlete.answer, opening, room)
        try await assertSameShape(
            athlete.answer, .init("GET", "/api/chat/conversations"),
            try await live.get("/api/chat/conversations", query: ["limit": "200", "offset": "0"]))
    }

    /// The status of a room the server already held.
    private static let heldStatus = 200
}
