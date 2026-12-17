// ABOUTME: Tests what the coach's two pages ask of their desk: whether something waits on them, and who a brief's link names.
// ABOUTME: An athlete past the first page is found without growing the list on screen; one the roster does not hold is not.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Coach pages")
@MainActor
struct CoachPagesTests {
    /// The captured digest with parts of it emptied.
    private func digest(alerted: Bool, decisions: Bool) throws -> CoachDigest {
        var body = try #require(
            try JSONSerialization.jsonObject(with: try Fixture.coachDigest.data()) as? [String: Any])
        if !decisions {
            body["decisions"] = [Any]()
        }
        if !alerted {
            var checkIns = try #require(body["check_ins"] as? [String: Any])
            checkIns["alerted"] = [Any]()
            body["check_ins"] = checkIns
        }
        return try WireCoding.makeDecoder().decode(
            CoachDigest.self, from: try JSONSerialization.data(withJSONObject: body))
    }

    @Test(
        "an alert or a decision waits on the coach; check-ins not answered yet do not",
        arguments: [(true, true, true), (true, false, true), (false, true, true), (false, false, false)])
    func waitsOnCoach(alerted: Bool, decisions: Bool, waits: Bool) throws {
        let digest = try digest(alerted: alerted, decisions: decisions)
        #expect(!digest.checkIns.waiting.isEmpty)
        #expect(digest.waitsOnCoach == waits)
    }

    /// A roster of three pages of one athlete each, by the offset asked for.
    private func pagedRoster(failingAt failure: String? = nil) throws -> AccountHarness {
        let captured = try JSONSerialization.jsonObject(with: try Fixture.coachRoster.data()) as? [String: Any]
        let template = try #require((captured?["athletes"] as? [[String: Any]])?.first)
        var pages: [String: Data] = [:]
        for index in 0..<3 {
            var athlete = template
            athlete["user_id"] = "athlete-\(index)"
            var page = try #require(captured)
            page["athletes"] = [athlete]
            page["next_offset"] = index < 2 ? index + 1 : NSNull()
            pages["\(index)"] = try JSONSerialization.data(withJSONObject: page)
        }
        let bodies = pages
        return try AccountHarness { request in
            guard let offset = request.query["offset"], offset != failure, let body = bodies[offset] else {
                return .status(503)
            }
            return StubResponse(status: 200, body: body)
        }
    }

    @Test("an athlete on the page shown is found without another read")
    func heldAthlete() async throws {
        let harness = try pagedRoster()
        let model = CoachRosterModel(session: harness.session)
        await model.load()

        #expect(await model.athlete("athlete-0")?.userID == "athlete-0")
        #expect(harness.server.requests.count == 1)
    }

    @Test("an athlete on a later page is found, and the list on screen stays as it was")
    func laterAthlete() async throws {
        let harness = try pagedRoster()
        let model = CoachRosterModel(session: harness.session)
        await model.load()
        let shown = model.roster.value

        #expect(await model.athlete("athlete-2")?.userID == "athlete-2")
        #expect(harness.server.requests.map { $0.query["offset"] } == ["0", "1", "2"])
        #expect(model.roster.value == shown)
    }

    @Test("a lookup before the roster was read reads it first")
    func lookupReadsTheRoster() async throws {
        let harness = try pagedRoster()
        let model = CoachRosterModel(session: harness.session)
        #expect(await model.athlete("athlete-1")?.userID == "athlete-1")
        #expect(model.standing == .coach)
        #expect(harness.server.requests.map { $0.query["offset"] } == ["0", "1"])
    }

    @Test("an athlete no page lists, or past a page that failed, is not found", arguments: [nil, "1"])
    func unknownAthlete(failure: String?) async throws {
        let harness = try pagedRoster(failingAt: failure)
        let model = CoachRosterModel(session: harness.session)
        await model.load()
        #expect(model.standing == .coach)
        #expect(await model.athlete(failure == nil ? "someone-else" : "athlete-2") == nil)
        #expect(harness.server.requests.compactMap { $0.query["offset"] }.last == failure ?? "2")
        #expect(model.moreError == nil)
    }
}
