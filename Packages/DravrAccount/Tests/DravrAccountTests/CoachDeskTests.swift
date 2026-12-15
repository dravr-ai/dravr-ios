// ABOUTME: Tests the coach's desk: the digest and its Valider / Garder, the roster a page at a time, the unread count, the gate.
// ABOUTME: Each decision refusal the server documents leaves the note the screen words, or reads the digest again.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

@Suite("Coach desk")
@MainActor
struct CoachDeskTests {
    nonisolated private static let digestRoute = "GET /api/coach/brief/digest"
    nonisolated private static let decisionRoute = "POST /api/coach/brief/decisions"
    nonisolated private static let rosterRoute = "GET /api/coach/roster"
    nonisolated private static let unreadRoute = "GET /api/coach/unread"
    nonisolated private static let lea = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a105"

    @Test("the digest reads its tally, its decisions with their evidence, and the hour the plans stay")
    func digest() async throws {
        let harness = try AccountHarness(routes: [Self.digestRoute: try .capture(200, .coachDigest)])
        let model = CoachTodayModel(session: harness.session)

        await model.load()

        let digest = try #require(model.digest.value)
        #expect(digest.checkIns.sharing == 12)
        #expect(digest.checkIns.answered == 9)
        #expect(digest.checkIns.planOK == 7)
        #expect(digest.checkIns.waiting.map(\.name) == ["Jade", "Noah", "Sami"])
        let ines = try #require(digest.checkIns.alerted.first)
        #expect(digest.checkIns.alerted.map(\.name) == ["Inès"])
        #expect(ines.report == "Strong pain · Plan on pause")
        #expect(ines.alertedAt == WireCoding.timestamp("2026-11-26T12:52:00Z"))
        let lea = try #require(digest.decisions.first)
        #expect(lea.validateLabel == "Valider Threshold 3 × 8 min")
        #expect(lea.keepLabel == "Garder Threshold 4 × 8 min")
        #expect(lea.evidence?.hasPrefix("Tired") == true)
        #expect(lea.dates.first?.isToday == true)
        let tom = try #require(digest.decisions.last)
        #expect(tom.evidence == nil)
        #expect(tom.dates.map(\.isToday) == [true, false])
        #expect(digest.earliestDecideBy == WireCoding.timestamp("2026-11-26T20:00:00Z"))
    }

    @Test("Valider sends the athlete and the call, and the digest it answers with replaces the one shown")
    func validate() async throws {
        let harness = try AccountHarness(routes: [
            Self.digestRoute: try .capture(200, .coachDigest),
            Self.decisionRoute: try .capture(200, .coachDecisionValidated),
        ])
        let model = CoachTodayModel(session: harness.session)
        await model.load()
        let lea = try #require(model.digest.value?.decisions.first)

        await model.decide(.validate, on: lea)

        #expect(model.digest.value?.decisions.map(\.name) == ["Tom"])
        #expect(model.note(for: Self.lea) == .decided(.validate, name: "Léa"))
        #expect(model.deciding.isEmpty)
        let sent = try #require(harness.server.requests.last { $0.route == Self.decisionRoute })
        let body = try #require(try JSONSerialization.jsonObject(with: sent.body) as? [String: String])
        #expect(body == ["athlete_user_id": Self.lea, "decision": "validate"])
    }

    @Test("reading the digest again drops the confirmations of calls made before that read")
    func reloadDropsOlderNotes() async throws {
        let harness = try AccountHarness(routes: [
            Self.digestRoute: try .capture(200, .coachDigest),
            Self.decisionRoute: try .capture(200, .coachDecisionValidated),
        ])
        let model = CoachTodayModel(session: harness.session)
        await model.load()
        let lea = try #require(model.digest.value?.decisions.first)
        await model.decide(.validate, on: lea)
        #expect(model.note(for: Self.lea) == .decided(.validate, name: "Léa"))

        await model.load()

        #expect(model.notes.isEmpty)
    }

    @Test("a read that fails keeps the confirmations shown")
    func failedReloadKeepsNotes() async throws {
        let digests = AnswerQueue([try .capture(200, .coachDigest), .status(503)])
        let decision = try StubResponse.capture(200, .coachDecisionValidated)
        let harness = try AccountHarness { request in
            request.route == Self.decisionRoute ? decision : digests.next()
        }
        let model = CoachTodayModel(session: harness.session)
        await model.load()
        let lea = try #require(model.digest.value?.decisions.first)
        await model.decide(.validate, on: lea)

        await model.load()

        #expect(model.note(for: Self.lea) == .decided(.validate, name: "Léa"))
    }

    @Test("a proposal that no longer waits reads the digest again and leaves no note")
    func nothingPending() async throws {
        let harness = try AccountHarness(routes: [
            Self.digestRoute: try .capture(200, .coachDigest),
            Self.decisionRoute: try .capture(404, .coachDecisionNothingPending),
        ])
        let model = CoachTodayModel(session: harness.session)
        await model.load()
        let lea = try #require(model.digest.value?.decisions.first)

        await model.decide(.keep, on: lea)

        #expect(model.note(for: Self.lea) == nil)
        #expect(harness.server.routes.filter { $0 == Self.digestRoute }.count == 2)
    }

    @Test(
        "a refused decision leaves the note the screen words",
        arguments: [
            (Fixture.coachDecisionNotCoached, 403, DecisionNote.notCoached(name: "Léa")),
            (Fixture.coachDecisionConflict, 409, DecisionNote.conflict(name: "Léa")),
        ])
    func refused(fixture: Fixture, status: Int, note: DecisionNote) async throws {
        let harness = try AccountHarness(routes: [
            Self.digestRoute: try .capture(200, .coachDigest),
            Self.decisionRoute: try .capture(status, fixture),
        ])
        let model = CoachTodayModel(session: harness.session)
        await model.load()
        let lea = try #require(model.digest.value?.decisions.first)

        await model.decide(.validate, on: lea)

        #expect(model.note(for: Self.lea) == note)
    }

    @Test("a decision the server failed can be sent again, and its success replaces the failure")
    func failedThenSent() async throws {
        let answers = AnswerQueue([.status(503), try .capture(200, .coachDecisionValidated)])
        let digest = try StubResponse.capture(200, .coachDigest)
        let harness = try AccountHarness { request in
            request.route == Self.decisionRoute ? answers.next() : digest
        }
        let model = CoachTodayModel(session: harness.session)
        await model.load()
        let lea = try #require(model.digest.value?.decisions.first)

        await model.decide(.validate, on: lea)
        #expect(model.note(for: Self.lea) == .failed(name: "Léa"))

        await model.decide(.validate, on: lea)
        #expect(model.note(for: Self.lea) == .decided(.validate, name: "Léa"))
        #expect(model.notes.count == 1)
    }

    @Test("the roster reads its first page, and a coach reads as one")
    func roster() async throws {
        let harness = try AccountHarness(routes: [Self.rosterRoute: try .capture(200, .coachRoster)])
        let model = CoachRosterModel(session: harness.session)
        #expect(model.standing == .unknown)

        await model.load()

        let roster = try #require(model.roster.value)
        #expect(model.standing == .coach)
        #expect(roster.athletes.count == 5)
        #expect(roster.nextOffset == nil)
        #expect(roster.athletes.filter { !$0.status.sharesWithCoach }.count == 3)
        #expect(roster.athletes.first { $0.status == .noSource }?.status.sharesWithCoach == true)
        #expect(roster.athletes.first?.groups.first?.name == "Route — Gran Fondo")
        #expect(harness.server.requests.first?.query == ["offset": "0"])
    }

    @Test("only an athlete who shares opens for the coach: not one who owes the Terms, nor a status unknown here")
    func rosterStatusShares() {
        #expect(RosterStatus.shared.sharesWithCoach)
        #expect(RosterStatus.noSource.sharesWithCoach)
        #expect(!RosterStatus.noCoachConsent.sharesWithCoach)
        #expect(!RosterStatus.termsPending.sharesWithCoach)
        #expect(RosterStatus(rawValue: "terms_pending") == .termsPending)
        #expect(!RosterStatus(rawValue: "a_status_from_a_newer_server").sharesWithCoach)
    }

    @Test("a roster refused with 403 reads as an account that coaches no one")
    func notACoach() async throws {
        let harness = try AccountHarness(routes: [Self.rosterRoute: try .capture(403, .coachRosterRefused)])
        let model = CoachRosterModel(session: harness.session)

        await model.load()

        #expect(model.standing == .notCoach)
    }

    @Test("a roster that cannot be read leaves the question open")
    func unreadable() async throws {
        let harness = try AccountHarness(routes: [Self.rosterRoute: .status(503)])
        let model = CoachRosterModel(session: harness.session)

        await model.load()

        guard case .unreadable = model.standing else {
            Issue.record("a 503 read as \(model.standing)")
            return
        }
    }

    @Test("a further page that fails keeps the athletes and says why, and reading it again appends it")
    func loadMoreFailsThenAppends() async throws {
        let held = try capturedCount()
        let answers = AnswerQueue([
            StubResponse(status: 200, body: try rosterPage(nextOffset: held)),
            .status(503),
            StubResponse(status: 200, body: try rosterPage(nextOffset: nil, onlyFirst: 1, id: "later-athlete")),
        ])
        let harness = try AccountHarness { _ in answers.next() }
        let model = CoachRosterModel(session: harness.session)
        await model.load()

        await model.loadMore()

        #expect(model.moreError?.apiError != nil)
        #expect(model.roster.value?.athletes.count == held)
        #expect(model.roster.value?.nextOffset == held)
        #expect(!model.isLoadingMore)

        await model.loadMore()

        #expect(model.moreError == nil)
        #expect(model.roster.value?.athletes.count == held + 1)
        #expect(model.roster.value?.athletes.last?.userID == "later-athlete")
        #expect(model.roster.value?.nextOffset == nil)
        #expect(
            harness.server.requests.map(\.query) == [["offset": "0"], ["offset": "\(held)"], ["offset": "\(held)"]])
    }

    @Test("a further page whose load is cancelled keeps the athletes and leaves no failure to show")
    func loadMoreCancelled() async throws {
        let held = try capturedCount()
        let answers = AnswerQueue([
            StubResponse(status: 200, body: try rosterPage(nextOffset: held)),
            StubResponse(status: 200, body: try rosterPage(nextOffset: nil, onlyFirst: 1, id: "later-athlete")),
        ])
        let gate = AnswerGate()
        // The second roster request, the further page, waits before it is sent.
        let harness = try AccountHarness(
            transport: { UnsentTransport(base: $0, gate: gate, route: Self.rosterRoute, heldArrival: 2) },
            { _ in answers.next() })
        let model = CoachRosterModel(session: harness.session)
        await model.load()

        let loading = Task { await model.loadMore() }
        try await eventually { await gate.isHolding }
        loading.cancel()
        await gate.open()
        await loading.value

        #expect(model.moreError == nil)
        #expect(model.roster.value?.athletes.count == held)
        #expect(model.roster.value?.nextOffset == held)
        #expect(model.roster.value?.athletes.contains { $0.userID == "later-athlete" } == false)
        #expect(!model.isLoadingMore)
    }

    @Test("the unread read counts what the server counts and names the room of each athlete")
    func unread() async throws {
        let harness = try AccountHarness(routes: [Self.unreadRoute: try .capture(200, .coachUnread)])
        let model = CoachUnreadModel(session: harness.session)
        #expect(model.badge == 0)

        await model.load()

        let unread = try #require(model.unread.value)
        #expect(unread.unreadAthletes == 2)
        #expect(model.badge == 2)
        #expect(unread.athletes.map(\.userID) == [Self.lea, "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a104"])
        #expect(model.groupID(of: Self.lea) == "e3a7c9d2-1111-4c55-9a00-00000000a001")
        #expect(model.groupID(of: "not-unread") == nil)
        #expect(harness.server.routes == [Self.unreadRoute])
    }

    @Test("an unread read that fails keeps the count the server last gave, and a refusal leaves none")
    func unreadFailureKeepsTheCount() async throws {
        let answers = AnswerQueue([try .capture(200, .coachUnread), .status(503)])
        let harness = try AccountHarness { _ in answers.next() }
        let model = CoachUnreadModel(session: harness.session)
        await model.load()

        await model.load()

        #expect(model.unread.error != nil)
        #expect(model.badge == 2)

        let refused = try AccountHarness(routes: [Self.unreadRoute: try .capture(403, .coachRosterRefused)])
        let stranger = CoachUnreadModel(session: refused.session)
        await stranger.load()
        #expect(stranger.unread.error?.apiError?.refusal != nil)
        #expect(stranger.badge == 0)
    }

    @Test("the next page appends at the offset the last one named, each athlete once")
    func nextPage() throws {
        let first = RosterPage(athletes: [athlete("a"), athlete("b")], nextOffset: 2)
        let second = RosterPage(athletes: [athlete("b"), athlete("c")], nextOffset: nil)

        let roster = Roster(first).appending(second)

        #expect(roster.athletes.map(\.id) == ["a", "b", "c"])
        #expect(roster.nextOffset == nil)
    }

    /// The captured roster as one page that names `nextOffset`, holding its first `onlyFirst`
    /// athletes when given, the first of them under `id`.
    private func rosterPage(nextOffset: Int?, onlyFirst: Int? = nil, id: String? = nil) throws -> Data {
        var page = try #require(
            try JSONSerialization.jsonObject(with: try Fixture.coachRoster.data()) as? [String: Any])
        var athletes = try #require(page["athletes"] as? [[String: Any]])
        if let onlyFirst {
            athletes = Array(athletes.prefix(onlyFirst))
        }
        if let id, !athletes.isEmpty {
            athletes[0]["user_id"] = id
        }
        page["athletes"] = athletes
        page["next_offset"] = nextOffset ?? NSNull()
        return try JSONSerialization.data(withJSONObject: page)
    }

    /// How many athletes the captured roster holds.
    private func capturedCount() throws -> Int {
        let page = try JSONSerialization.jsonObject(with: try Fixture.coachRoster.data()) as? [String: Any]
        return try #require(page?["athletes"] as? [Any]).count
    }

    private func athlete(_ id: String) -> RosterAthlete {
        RosterAthlete(userID: id, name: id, groups: [], status: .shared)
    }
}

/// The answers one route gives in turn, the last one repeated once the others are used.
private final class AnswerQueue: Sendable {
    private let answers: Mutex<[StubResponse]>

    init(_ answers: [StubResponse]) {
        self.answers = Mutex(answers)
    }

    func next() -> StubResponse {
        answers.withLock { queued in
            queued.count > 1 ? queued.removeFirst() : queued[0]
        }
    }
}
