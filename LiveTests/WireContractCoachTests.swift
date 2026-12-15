// ABOUTME: The wire contract of the coach shell: the scripted coach's digest, roster, unread, room, lane and draft routes, live.
// ABOUTME: Each body ScriptedCoach serves is compared by shape with the server's answer to the seeded coach, a proposal laid first.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

extension WireContractTests {
    /// The coach's desk: the unread count, a proposal laid on the seeded athlete, the digest that
    /// lists it, Garder on it, Garder again once nothing waits, and the athlete opened.
    ///
    /// Garder, not Valider: keeping the live plan leaves the athlete's plan and room as the seed
    /// laid them for the suites that follow, where Valider would publish the draft and tell the
    /// athlete. The keys only Valider answers with (`athlete_notified`, `posted_in_room`,
    /// `calendar_push`) are therefore not compared live.
    @objc
    func testCoachDeskKeepsItsShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.rooms), at: base)
        let coach = ScriptedCoach(issuer: base.absoluteString)
        let roster = try await live.get("/api/coach/roster")
        try await assertSameShape(coach.answer, .init("GET", "/api/coach/roster"), roster)
        try await assertSameShape(
            coach.answer, .init("GET", "/api/coach/unread"), try await live.get("/api/coach/unread"))
        let (athleteID, groupID) = try sharingAthlete(in: roster)

        _ = try await layProposal(on: athleteID, in: groupID, as: live)
        let digest = try await live.get("/api/coach/brief/digest")
        let decisions = (digest.json as? [String: Any])?["decisions"] as? [[String: Any]] ?? []
        XCTAssertFalse(decisions.isEmpty, "The proposal laid on the seeded athlete is not in the digest.")
        try await assertSameShape(coach.answer, .init("GET", "/api/coach/brief/digest"), digest)

        // A lock-screen Garder naming a proposal version that is not the one waiting decides nothing.
        let stale: [String: Any] = [
            "athlete_user_id": athleteID, "decision": "keep", "proposal": "\(UUID().uuidString.lowercased()):1",
        ]
        let changed = try await live.post("/api/coach/brief/decisions", json: stale)
        XCTAssertEqual(
            ((changed.json as? [String: Any])?["details"] as? [String: Any])?["reason"] as? String, "proposal_changed",
            "A decision on a version that no longer waits was not refused proposal_changed (HTTP \(changed.status)).")
        try await assertSameShape(
            coach.answer,
            .init(
                "POST", "/api/coach/brief/decisions",
                body: Data(#"{"athlete_user_id":"\#(ScriptedCoach.leaID)","decision":"keep","proposal":"x:1"}"#.utf8)),
            changed)

        let keep: [String: Any] = ["athlete_user_id": athleteID, "decision": "keep"]
        try await assertSameShape(
            coach.answer,
            .init(
                "POST", "/api/coach/brief/decisions",
                body: Data(#"{"athlete_user_id":"\#(ScriptedCoach.leaID)","decision":"keep"}"#.utf8)),
            try await live.post("/api/coach/brief/decisions", json: keep))

        // Nothing waits any more, so a second Garder is refused; the scripted refusal is compared
        // by its body, the API error envelope, as the refused turn is.
        let refused = try await live.post("/api/coach/brief/decisions", json: keep)
        XCTAssertGreaterThanOrEqual(refused.status, 400, "A decision with nothing waiting was not refused.")
        let scripted = await coach.answer(
            .init(
                "POST", "/api/coach/brief/decisions",
                body: Data(#"{"athlete_user_id":"\#(UUID().uuidString)","decision":"keep"}"#.utf8)))
        guard case .json(_, let body) = scripted, let liveBody = refused.json else {
            return XCTFail("A decision refusal is not a JSON body on both sides (HTTP \(refused.status)).")
        }
        report(
            JSONShape.compare(scripted: try JSONSerialization.jsonObject(with: body), live: liveBody),
            for: "POST /api/coach/brief/decisions, refused")
        try await assertSameShape(
            coach.answer, .init("POST", "/api/coach/brief/opened"),
            try await live.post("/api/coach/brief/opened", json: ["athlete_user_id": athleteID]))
    }

    /// An athlete's room as the coach opens it: the conversation list, the coach's thread about an
    /// athlete, the group and its transcript.
    @objc
    func testCoachRoomRoutesKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.rooms), at: base)
        let coach = ScriptedCoach(issuer: base.absoluteString)
        let (athleteID, groupID) = try sharingAthlete(in: try await live.get("/api/coach/roster"))

        try await assertSameShape(
            coach.answer, .init("GET", "/api/chat/conversations"), try await live.get("/api/chat/conversations"))
        try await assertSameShape(
            coach.answer, .init("POST", "/api/chat/athletes/\(ScriptedCoach.tomID)/thread"),
            try await live.post("/api/chat/athletes/\(athleteID)/thread", json: ["group_id": groupID]))
        try await assertSameShape(
            coach.answer, .init("GET", "/api/groups/\(ScriptedCoach.leaGroupID)"),
            try await live.get("/api/groups/\(groupID)"))
        try await assertSameShape(
            coach.answer, .init("GET", "/api/chat/groups/\(ScriptedCoach.leaGroupID)/transcript"),
            try await live.get("/api/chat/groups/\(groupID)/transcript"))
    }

    /// The coach's draft card in the private lane: the subject-plan read with a proposal laid, the
    /// date put back to the live plan, then the publish (« Proposer à »).
    ///
    /// The publish runs after the revert, so the draft it makes live holds the athlete's own
    /// sessions on every date: the athlete's plan reads as the seed laid it for the suites that
    /// follow, and no day-change line reaches the room.
    @objc
    func testCoachDraftRoutesKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.rooms), at: base)
        let coach = ScriptedCoach(issuer: base.absoluteString)
        let (athleteID, groupID) = try sharingAthlete(in: try await live.get("/api/coach/roster"))
        let (threadID, date) = try await layProposal(on: athleteID, in: groupID, as: live)
        let scripted = "/api/chat/conversations/\(ScriptedCoach.leaWorkThreadID)/subject-plan"
        let path = "/api/chat/conversations/\(threadID)/subject-plan"

        let read = try await live.get(path)
        let proposed = (read.json as? [String: Any])?["proposed_dates"] as? [String] ?? []
        XCTAssertTrue(proposed.contains(date), "The date laid on the draft, \(date), is not proposed: \(proposed).")
        try await assertSameShape(coach.answer, .init("GET", scripted), read)

        let reverted = try await live.post("\(path)/draft/dates/\(date)/revert")
        let left = (reverted.json as? [String: Any])?["proposed_dates"] as? [String] ?? []
        XCTAssertFalse(left.contains(date), "The revert left \(date) proposed.")
        try await assertSameShape(
            coach.answer, .init("POST", "\(scripted)/draft/dates/\(ScriptedCoach.proposedDate)/revert"), reverted)

        try await assertSameShape(
            coach.answer,
            .init("POST", "\(scripted)/publish", body: Data(#"{"overwrite_athlete_changes":false}"#.utf8)),
            try await live.post("\(path)/publish", json: ["overwrite_athlete_changes": false]))
    }

    // MARK: - Steps

    /// The first athlete of `roster` who shares with the coach, with a group they are coached in.
    ///
    /// Sharing is `shared` or `no_source`, as the app's `sharesWithCoach` reads it: the seeded
    /// athlete shares with no training source connected, which the server serves as `no_source`,
    /// and the digest and the coach's thread take them all the same. `no_coach_consent` and
    /// `terms_pending` are refused by every coach read, as is a status this suite does not know.
    private func sharingAthlete(in roster: LiveAnswer) throws -> (athleteID: String, groupID: String) {
        let athletes = (roster.json as? [String: Any])?["athletes"] as? [[String: Any]] ?? []
        let athlete = try XCTUnwrap(
            athletes.first { ($0["status"] as? String).map(Self.sharingStatuses.contains) ?? false },
            "The seeded coach's roster lists no athlete who shares; statuses: "
                + "\(athletes.map { $0["status"] as? String ?? "none" }).")
        let athleteID = try XCTUnwrap(athlete["user_id"] as? String, "The roster's athlete has no id.")
        let groupID = try XCTUnwrap(
            (athlete["groups"] as? [[String: Any]])?.first?["id"] as? String, "The roster's athlete has no group.")
        return (athleteID, groupID)
    }

    /// Adds a session to the coach's draft of the athlete's plan on the last day of their week,
    /// which the seed's plan week holds and which is never before their today: a proposal that
    /// waits on the coach whatever the day the suite runs, and that no hourly default decides.
    /// Returns the coach's thread about the athlete and the date laid.
    private func layProposal(
        on athleteID: String, in groupID: String, as live: LiveSession
    ) async throws -> (threadID: String, date: String) {
        let thread = try await live.post("/api/chat/athletes/\(athleteID)/thread", json: ["group_id": groupID])
        let threadID = try XCTUnwrap(
            (thread.json as? [String: Any])?["id"] as? String, "The coach's thread about the athlete has no id.")
        let plan = try await live.get("/api/chat/conversations/\(threadID)/subject-plan")
        let today = try XCTUnwrap(
            (plan.json as? [String: Any])?["today"] as? String, "The athlete's plan names no today.")
        let date = try XCTUnwrap(Self.lastDayOfWeek(from: today), "The athlete's today \(today) is not a date.")
        let added = try await live.post(
            "/api/chat/conversations/\(threadID)/subject-plan/draft/days/\(date)/sessions",
            json: [
                "day": [
                    "rest": false, "sport": "run", "workout": Self.laidWorkout,
                    "duration_min": Self.laidMinutes,
                ]
            ])
        XCTAssertEqual(added.status, Self.okStatus, "The session was not added to the coach's draft on \(date).")
        return (threadID, date)
    }

    /// The roster statuses of an athlete who shares with the coach, with or without a source: the
    /// only ones a live test opens (`LiveRoomsTests` picks its athlete by them too).
    nonisolated static let sharingStatuses: Set<String> = ["shared", "no_source"]

    /// The session the contract lays on the draft, named so a reader of the stack knows its origin.
    private static let laidWorkout = "Wire contract run, 30 min"
    /// Its length in minutes.
    private static let laidMinutes = 30
    /// The status of a write the server applied.
    private static let okStatus = 200

    /// The Sunday of the ISO week holding `day` (`YYYY-MM-DD`), in the same form.
    private static func lastDayOfWeek(from day: String) -> String? {
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateSeparator(.dash)
        // A day that does not parse has no week; the caller fails naming the day it was given.
        guard let date = try? style.parse(day) else {
            return nil
        }
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date),
            let sunday = calendar.date(byAdding: .day, value: -1, to: week.end)
        else {
            return nil
        }
        return style.format(sunday)
    }
}
