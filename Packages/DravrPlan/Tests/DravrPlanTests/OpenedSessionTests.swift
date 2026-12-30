// ABOUTME: Tests opening the session Today shows: found in the plan by its place and words, or said to have changed.
// ABOUTME: And what the sheet offers for it: how far it moves, and removal only from a date that holds another.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Opened session")
struct OpenedSessionTests {
    private nonisolated static let easyRun = DraftFixture.plannedThursday

    private func model(_ server: StubServer) throws -> OwnPlanModel {
        OwnPlanModel(plans: OwnPlanClient(session: try server.signedInSession(), locale: "fr"))
    }

    /// The session as Today sends it.
    private func shown(_ title: String, position: Int = 0) throws -> TodaySession {
        try Fixture.decode(
            TodaySession.self,
            from: """
                {"position": \(position), "title": "\(title)", "sport": "run", "duration_seconds": 2400,
                 "intensity": "Z2", "target_zones": [], "steps": [], "placements": []}
                """)
    }

    private func thursday() throws -> CivilDate {
        try #require(CivilDate(DraftFixture.thursday))
    }

    @Test("a session of Today opens from the plan held, with no second read")
    func opensFromThePlanHeld() async throws {
        let read = try OwnPlanFixture.body()
        let server = StubServer { _ in .json(200, read) }
        let model = try model(server)
        await model.load()

        let opened = try #require(await model.open(try shown(Self.easyRun), on: try thursday()))

        #expect(server.requests.count == 1)
        #expect(opened.session.workout == Self.easyRun)
        #expect(opened.today == model.plan?.today)
        #expect(opened.lastDay > opened.today)
        #expect(opened.lastDay.mondayOfWeek.adding(days: 6) == opened.lastDay)
        #expect(!opened.sharesItsDate)
        #expect(model.revision == 0)
    }

    @Test("with no plan held, the tap reads it")
    func readsThePlan() async throws {
        let read = try OwnPlanFixture.body()
        let server = StubServer { _ in .json(200, read) }
        let model = try model(server)

        #expect(await model.open(try shown(Self.easyRun), on: try thursday()) != nil)
        #expect(server.requests.map(\.path) == ["/api/me/plan"])
    }

    @Test("a session the plan no longer holds there is said to have changed, and the pages read again")
    func changed() async throws {
        let read = try OwnPlanFixture.body(thursday: ["workout": "Tempo"])
        let server = StubServer { _ in .json(200, read) }
        let model = try model(server)
        await model.load()

        #expect(await model.open(try shown(Self.easyRun), on: try thursday()) == nil)
        #expect(server.requests.count == 2)
        #expect(model.refusal == .planChanged)
        #expect(model.revision == 1)
    }

    @Test("a plan that cannot be read opens nothing and is not said to have changed")
    func unread() async throws {
        let server = StubServer { _ in .json(500, "{}") }
        let model = try model(server)

        #expect(await model.open(try shown(Self.easyRun), on: try thursday()) == nil)
        #expect(model.refusal == nil)
        #expect(model.loadError != nil)
        #expect(model.revision == 0)
    }
}
