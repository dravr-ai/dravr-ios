// ABOUTME: Tests who the coach's home puts in the queue and in what order, and « Traité » with its undo on a roster row.
// ABOUTME: Rows are decoded from the server's shape, so a field the app misreads fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Coach queue")
@MainActor
struct CoachQueueTests {
    nonisolated private static let rosterRoute = "GET /api/coach/roster"
    nonisolated private static let dismissRoute = "POST /api/coach/attention/dismiss"
    nonisolated private static let restoreRoute = "POST /api/coach/attention/restore"

    @Test("pain comes first, then proposals, then the server's reasons by rank; one athlete is listed once")
    func order() throws {
        let digest = try digest(alerted: ["ines"], decisions: ["lea"])
        let roster = try rows([
            row("calm"), row("sofia", ranks: [600_000]), row("lea", ranks: [500_000]),
            row("marc", ranks: [900_000, 300_000]), row("ines"),
        ])

        let queue = CoachQueue(digest: digest, roster: roster)

        #expect(queue.needing.map(\.id) == ["ines", "lea", "marc", "sofia"])
        #expect(queue.needing[1].decision != nil)
        #expect(queue.needing[1].reasons.count == 1)
        #expect(queue.needing[2].reasons.map(\.rank) == [300_000, 900_000])
        #expect(queue.calm.map(\.userID) == ["calm"])
    }

    @Test("an athlete whose training the coach cannot see is never listed as fine")
    func unseen() throws {
        let roster = try rows([
            row("shares"), row("no-source", status: "no_source"), row("revoked", status: "no_coach_consent"),
            row("terms", status: "terms_pending"),
        ])

        let queue = CoachQueue(digest: nil, roster: roster)

        #expect(queue.calm.map(\.userID) == ["shares"])
        #expect(queue.unread.map(\.userID) == ["no-source", "revoked", "terms"])
        #expect(queue.needing.isEmpty)
    }

    @Test("a reason already handled does not hold its athlete in the queue")
    func handledIsCalm() throws {
        let roster = try rows([row("marc", ranks: [300_000], dismissedAt: "2026-12-28T09:00:00Z")])

        let queue = CoachQueue(digest: nil, roster: roster)

        #expect(queue.needing.isEmpty)
        #expect(queue.calm.map(\.userID) == ["marc"])
    }

    @Test("a proposal for an athlete on a page not read yet still waits")
    func decisionWithoutRow() throws {
        let queue = CoachQueue(digest: try digest(alerted: [], decisions: ["lea"]), roster: [])

        #expect(queue.needing.map(\.id) == ["lea"])
        #expect(queue.needing.first?.athlete == nil)
    }

    @Test("a captured row reads its form, its place in the plan and its reason with the values it takes")
    func capturedRow() async throws {
        let harness = try AccountHarness(routes: [Self.rosterRoute: try .capture(200, .coachRoster)])
        let model = CoachRosterModel(session: harness.session)

        await model.load()

        let shared = try #require(model.roster.value?.athletes.first { $0.status == .shared })
        #expect(shared.training?.form?.band == "insufficient_history")
        #expect(shared.training?.daysSinceLastActivity == 12)
        let reason = try #require(shared.openReasons.first)
        #expect(reason.key == "coachHome.reason.nothingReceived")
        #expect(reason.params.number("days") == 12)
        #expect(reason.evidence.first?.params.text("provider") == "strava")
    }

    @Test("« Traité » sends each open reason with its signal, and Undo puts the athlete back")
    func handleAndUndo() async throws {
        let harness = try AccountHarness(routes: [
            Self.rosterRoute: StubResponse(status: 200, body: page([row("marc", ranks: [300_000, 900_000])])),
            Self.dismissRoute: StubResponse(
                status: 200,
                body: Data(#"{"reason_id": "r", "fingerprint": "f", "dismissed_at": "2026-12-28T09:00:00Z"}"#.utf8)),
            Self.restoreRoute: StubResponse(status: 200, body: Data(#"{"reason_id": "r", "restored": true}"#.utf8)),
        ])
        let model = CoachRosterModel(session: harness.session)
        await model.load()
        let marc = try #require(model.roster.value?.athletes.first)

        await model.markHandled(marc)

        #expect(model.roster.value?.athletes.first?.openReasons.isEmpty == true)
        #expect(model.handled?.name == "marc")
        #expect(model.marking.isEmpty)
        let sent = try harness.server.requests.filter { $0.route == Self.dismissRoute }.map {
            try JSONSerialization.jsonObject(with: $0.body) as? [String: String]
        }
        #expect(
            sent == [
                ["athlete_user_id": "marc", "reason_id": "reason-300000", "fingerprint": "signal-300000"],
                ["athlete_user_id": "marc", "reason_id": "reason-900000", "fingerprint": "signal-900000"],
            ])

        await model.undoHandled()

        #expect(model.roster.value?.athletes.first?.openReasons.count == 2)
        #expect(model.handled == nil)
    }

    @Test("a mark the server failed keeps the athlete in the queue and says so")
    func handleFails() async throws {
        let harness = try AccountHarness(routes: [
            Self.rosterRoute: StubResponse(status: 200, body: page([row("marc", ranks: [300_000])])),
            Self.dismissRoute: .status(503),
        ])
        let model = CoachRosterModel(session: harness.session)
        await model.load()

        await model.markHandled(try #require(model.roster.value?.athletes.first))

        #expect(model.roster.value?.athletes.first?.openReasons.count == 1)
        #expect(model.markFailure == .handling(athleteUserID: "marc"))
        #expect(model.handled == nil)
    }

    @Test("the rest of the roster is read to its last page, and a page that fails stops the reading")
    func loadRest() async throws {
        let harness = try AccountHarness { request in
            switch request.query["offset"] {
            case "0": StubResponse(status: 200, body: page([row("a")], next: 1))
            case "1": StubResponse(status: 200, body: page([row("b")], next: 2))
            default: StubResponse(status: 200, body: page([row("c")]))
            }
        }
        let model = CoachRosterModel(session: harness.session)
        await model.load()

        await model.loadRest()

        #expect(model.roster.value?.athletes.map(\.userID) == ["a", "b", "c"])
        #expect(model.roster.value?.nextOffset == nil)

        let failing = try AccountHarness { request in
            request.query["offset"] == "0"
                ? StubResponse(status: 200, body: page([row("a")], next: 1)) : .status(503)
        }
        let stopped = CoachRosterModel(session: failing.session)
        await stopped.load()

        await stopped.loadRest()

        #expect(stopped.moreError != nil)
        #expect(stopped.roster.value?.athletes.map(\.userID) == ["a"])
    }

    // MARK: - Rows in the server's shape

    private func rows(_ rows: [String]) throws -> [RosterAthlete] {
        try WireCoding.makeDecoder().decode(RosterPage.self, from: page(rows)).athletes
    }

    private func digest(alerted: [String], decisions: [String]) throws -> CoachDigest {
        let alerts = alerted.map {
            #"{"athlete_user_id": "\#($0)", "name": "\#($0)", "report": "Strong pain", "alerted_at": "2026-12-28T12:00:00Z"}"#
        }
        let waiting = decisions.map {
            #"{"athlete_user_id": "\#($0)", "name": "\#($0)", "dates": [], "validate_label": "v", "keep_label": "k"}"#
        }
        let body = """
            {"check_ins": {"sharing": 5, "answered": 1, "plan_ok": 0, "waiting": [],
             "alerted": [\(alerts.joined(separator: ","))]}, "decisions": [\(waiting.joined(separator: ","))]}
            """
        return try WireCoding.makeDecoder().decode(CoachDigest.self, from: Data(body.utf8))
    }
}

/// A roster page holding `rows`, naming `next` as the following page's offset.
private func page(_ rows: [String], next: Int? = nil) -> Data {
    Data(#"{"athletes": [\#(rows.joined(separator: ","))], "next_offset": \#(next.map(String.init) ?? "null")}"#.utf8)
}

/// One roster row with a reason per rank, each dismissed at `dismissedAt` when given.
private func row(_ id: String, status: String = "shared", ranks: [Int] = [], dismissedAt: String? = nil) -> String {
    let dismissed = dismissedAt.map { "\"\($0)\"" } ?? "null"
    let reasons = ranks.map {
        """
        {"id": "reason-\($0)", "rank": \($0), "key": "coachHome.reason.providerReconnect",
         "params": {"provider": "garmin"}, "evidence": [], "fingerprint": "signal-\($0)", "dismissed_at": \(dismissed)}
        """
    }
    return """
        {"user_id": "\(id)", "name": "\(id)", "groups": [], "status": "\(status)",
         "attention": [\(reasons.joined(separator: ","))]}
        """
}
