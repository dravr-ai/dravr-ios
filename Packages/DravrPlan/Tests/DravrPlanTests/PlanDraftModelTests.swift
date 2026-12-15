// ABOUTME: Tests the coach's draft card model over the live client: Proposer publishes, Plus tard sets the proposal aside and writes nothing.
// ABOUTME: Also a conflict and Publish anyway, a stopped share, a failed decision, a late read, and a new proposal after one.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Synchronization
import Testing

@Suite("Plan draft card")
@MainActor
struct PlanDraftModelTests {
    nonisolated private static let thread = "work-thread-1"
    nonisolated private static let read = "GET /api/chat/conversations/\(thread)/subject-plan"
    nonisolated private static let publish = "POST /api/chat/conversations/\(thread)/subject-plan/publish"

    @Test("a draft that changes dates shows them and offers both answers; nothing is written by reading")
    func load() async throws {
        let server = try serve([Self.read: [.json(200, try DraftFixture.open())]])
        let model = try makeModel(server)

        await model.load(conversationID: Self.thread)

        #expect(model.changes.map(\.date.description) == [DraftFixture.thursday, DraftFixture.friday])
        #expect(model.athleteName == DraftFixture.athleteName)
        #expect(model.isShown)
        #expect(model.canDecide)
        #expect(server.routes == [Self.read])
    }

    @Test("no open draft shows no card")
    func nothingToShow() async throws {
        let server = try serve([Self.read: [.json(200, try DraftFixture.closed())]])
        let model = try makeModel(server)

        await model.load(conversationID: Self.thread)

        #expect(!model.isShown)
        #expect(!model.canDecide)
    }

    @Test("Proposer publishes without overwriting, and the card says what reached the athlete")
    func publishes() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open())],
            Self.publish: [.json(200, try DraftFixture.published(push: DraftFixture.pushed()))],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        await model.publish()

        #expect(server.bodies(of: Self.publish) == [#"{"overwrite_athlete_changes":false}"#])
        #expect(model.outcome == .published(.pushed(complete: true)))
        #expect(model.changes.isEmpty)
        #expect(!model.canDecide)
        #expect(model.isShown)
    }

    @Test("Plus tard sets the proposal aside without a write: the draft stays and the answers go")
    func setsAside() async throws {
        let server = try serve([Self.read: [.json(200, try DraftFixture.open())]])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        model.setAside()

        #expect(server.routes == [Self.read])
        #expect(model.outcome == .setAside)
        #expect(model.changes.map(\.date.description) == [DraftFixture.thursday, DraftFixture.friday])
        #expect(model.isShown)
        #expect(!model.offersAnswers)
        #expect(model.failure == nil)
    }

    @Test("a proposal set aside stays so while reads bring the same changes")
    func setAsideHolds() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open()), .json(200, try DraftFixture.open())]
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)
        model.setAside()

        await model.load(conversationID: Self.thread)

        #expect(server.count(Self.read) == 2)
        #expect(model.outcome == .setAside)
        #expect(!model.offersAnswers)
    }

    @Test("a publish the athlete's changes refused shows the conflict, and Publish anyway overwrites them")
    func conflictThenOverwrite() async throws {
        let server = try serve([
            Self.read: [
                .json(200, try DraftFixture.open()), .json(200, try DraftFixture.open(conflicts: ["2026-11-23"])),
            ],
            Self.publish: [
                .json(409, try DraftFixture.conflict(weeks: ["2026-11-23"])),
                .json(200, try DraftFixture.published()),
            ],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        await model.publish()

        #expect(model.outcome == .conflict)
        #expect(model.subject?.draftState?.conflicts.map(\.weekStart.description) == ["2026-11-23"])
        #expect(model.failure == nil)
        #expect(model.canDecide)

        await model.publish()

        #expect(
            server.bodies(of: Self.publish) == [
                #"{"overwrite_athlete_changes":false}"#, #"{"overwrite_athlete_changes":true}"#,
            ])
        #expect(model.outcome == .published(.notPushed(reason: "no_calendar")))
    }

    @Test("an athlete who stopped sharing closes the card's answers and says why")
    func consentRevoked() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open())],
            Self.publish: [
                .json(403, try DraftFixture.refusal(code: "PermissionDenied", reason: "coach_sharing_revoked"))
            ],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        await model.publish()

        #expect(model.outcome == .consentRevoked)
        #expect(model.failure == nil)
        #expect(!model.canDecide)
    }

    @Test("an athlete who owes the Terms closes the card's answers, as its own outcome")
    func termsPending() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open())],
            Self.publish: [
                .json(403, try DraftFixture.refusal(code: "PermissionDenied", reason: "athlete_owes_terms"))
            ],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        await model.publish()

        #expect(model.outcome == .termsPending)
        #expect(model.failure == nil)
        #expect(!model.canDecide)
    }

    @Test("a draft read refused because the athlete owes the Terms says so, with no failure")
    func termsPendingOnRead() async throws {
        let server = try serve([
            Self.read: [.json(403, try DraftFixture.refusal(code: "PermissionDenied", reason: "athlete_owes_terms"))]
        ])
        let model = try makeModel(server)

        await model.load(conversationID: Self.thread)

        #expect(model.outcome == .termsPending)
        #expect(model.failure == nil)
    }

    @Test("a publish that fails keeps the draft and its answers, and says nothing reached the athlete")
    func publishFails() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open())],
            Self.publish: [.json(503, try DraftFixture.refusal(code: "ServiceUnavailable", reason: "busy"))],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        await model.publish()

        guard case .publish(let error) = model.failure else {
            Issue.record("a 503 publish left \(String(describing: model.failure))")
            return
        }
        #expect(error.status == 503)
        #expect(model.outcome == .none)
        #expect(model.changes.count == 2)
        #expect(model.canDecide)
        #expect(
            PlanDraftWords.failed(try #require(model.failure), name: "Léa", locale: Locale(identifier: "en"))
                == "Nothing was sent to Léa.")
    }

    @Test("a publish that finds the draft gone reads it again instead of failing")
    func draftGone() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open()), .json(200, try DraftFixture.closed())],
            Self.publish: [.json(404, try DraftFixture.refusal(code: "ResourceNotFound", reason: "no_draft"))],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)

        await model.publish()

        #expect(model.failure == nil)
        #expect(!model.isShown)
        #expect(server.count(Self.read) == 2)
    }

    @Test("a draft that ends while set aside lets the same changes, proposed again, be offered")
    func setAsideForgottenWhenDraftEnds() async throws {
        let server = try serve([
            Self.read: [
                .json(200, try DraftFixture.open()),
                .json(200, try DraftFixture.open(proposed: [])),
                .json(200, try DraftFixture.open()),
            ]
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)
        model.setAside()

        await model.load(conversationID: Self.thread)
        await model.load(conversationID: Self.thread)

        #expect(model.outcome == .none)
        #expect(model.offersAnswers)
    }

    @Test("a new proposal after one was set aside replaces the line, and another thread starts afresh")
    func newProposal() async throws {
        let server = try serve([
            Self.read: [
                .json(200, try DraftFixture.open(proposed: [DraftFixture.thursday])),
                .json(200, try DraftFixture.open()),
            ],
            "GET /api/chat/conversations/other/subject-plan": [.json(200, try DraftFixture.closed())],
        ])
        let model = try makeModel(server)
        await model.load(conversationID: Self.thread)
        model.setAside()
        #expect(model.outcome == .setAside)

        await model.load(conversationID: Self.thread)

        #expect(model.outcome == .none)
        #expect(model.canDecide)

        await model.load(conversationID: "other")

        #expect(model.outcome == .none)
        #expect(model.athleteName == DraftFixture.athleteName)
        #expect(!model.isShown)
    }

    @Test("a read sent while Proposer is on its way, answered after it, does not bring the draft back")
    func readDuringPublish() async throws {
        let server = try serve([
            Self.read: [.json(200, try DraftFixture.open())],
            Self.publish: [.json(200, try DraftFixture.published(push: DraftFixture.pushed()))],
        ])
        let publishGate = DraftGate()
        let readGate = DraftGate()
        // The publish waits before it is sent; the second read, the lane's, is answered with the
        // draft as it was and waits before the model sees it.
        let model = PlanDraftModel(
            drafts: HeldDrafts(
                base: PlanDraftClient(session: try server.signedInSession(), locale: "en"),
                publishGate: publishGate, readGate: readGate, heldRead: 2))
        await model.load(conversationID: Self.thread)

        let publishing = Task { await model.publish() }
        try await eventually { await publishGate.isHolding }
        let reading = Task { await model.load(conversationID: Self.thread) }
        try await eventually { await readGate.isHolding }
        await publishGate.open()
        await publishing.value
        await readGate.open()
        await reading.value

        #expect(server.routes == [Self.read, Self.read, Self.publish])
        #expect(model.outcome == .published(.pushed(complete: true)))
        #expect(model.changes.isEmpty)
        #expect(!model.canDecide)
    }

    // MARK: - Steps

    private func makeModel(_ server: StubServer) throws -> PlanDraftModel {
        PlanDraftModel(drafts: PlanDraftClient(session: try server.signedInSession(), locale: "en"))
    }

    /// A server answering each route (`METHOD /path`) with its answers in turn, the last repeated.
    private func serve(_ answers: [String: [StubResponse]]) throws -> StubServer {
        let queues = Mutex(answers)
        return StubServer { request in
            queues.withLock { queues in
                let route = "\(request.method) \(request.path)"
                guard var queue = queues[route], let first = queue.first else {
                    return .json(404, #"{"code":"ResourceNotFound","message":"not scripted"}"#)
                }
                if queue.count > 1 {
                    queue.removeFirst()
                    queues[route] = queue
                }
                return first
            }
        }
    }
}

extension StubServer {
    /// Every request as `METHOD /path`, in order.
    fileprivate var routes: [String] {
        requests.map { "\($0.method) \($0.path)" }
    }

    /// How many requests reached `route`.
    fileprivate func count(_ route: String) -> Int {
        routes.filter { $0 == route }.count
    }

    /// The bodies sent to `route`, in order.
    fileprivate func bodies(of route: String) -> [String] {
        requests.filter { "\($0.method) \($0.path)" == route }.map(\.body)
    }
}
