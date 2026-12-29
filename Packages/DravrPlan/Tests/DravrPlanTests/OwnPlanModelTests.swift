// ABOUTME: Tests the athlete's edits to their own plan over the real transport: each route's body, and what the model keeps after it.
// ABOUTME: The scripted server answers with the captured plan, changed as the write asked, or with the server's refusal.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@MainActor
@Suite("Own plan")
struct OwnPlanModelTests {
    private nonisolated static let thursday = DraftFixture.thursday
    private nonisolated static let friday = DraftFixture.friday
    private nonisolated static let easyRun = DraftFixture.plannedThursday

    private func model(_ server: StubServer) throws -> OwnPlanModel {
        OwnPlanModel(plans: OwnPlanClient(session: try server.signedInSession(), locale: "fr"))
    }

    private func thursdaySession(_ model: OwnPlanModel) throws -> PlanDay {
        let date = try #require(CivilDate(Self.thursday))
        return try #require(model.plan?.sessions(on: date).first)
    }

    @Test("a move names the session as it was seen, and undo moves it back from where it landed")
    func moveAndUndo() async throws {
        let read = try OwnPlanFixture.body()
        let moved = try OwnPlanFixture.body(thursday: ["date": Self.friday])
        let server = StubServer { request in
            .json(200, request.path.contains("/\(Self.thursday)/") ? moved : read)
        }
        let model = try model(server)
        await model.load()
        let friday = try #require(CivilDate(Self.friday))

        await model.move(try thursdaySession(model), to: friday)

        let move = try #require(server.requests.last)
        #expect(move.method == "POST")
        #expect(move.path == "/api/me/plan/days/\(Self.thursday)/0/move")
        #expect(move.query == "locale=fr")
        let body = try OwnPlanFixture.object(move.body)
        #expect(body["to_date"] as? String == Self.friday)
        #expect(body["origin"] as? String == "sheet")
        #expect(body["expect"] as? [String: String] == ["sport": "run", "workout": Self.easyRun])
        #expect(model.change == .moved(title: Self.easyRun, date: friday))
        #expect(model.canUndo)

        await model.undoLast()

        let back = try #require(server.requests.last)
        #expect(back.path == "/api/me/plan/days/\(Self.friday)/0/move")
        let undo = try OwnPlanFixture.object(back.body)
        #expect(undo["to_date"] as? String == Self.thursday)
        #expect(undo["origin"] as? String == "undo")
        #expect(model.change == nil)
        #expect(!model.canUndo)
        #expect(try thursdaySession(model).workout == Self.easyRun)
    }

    @Test("a rest day is undone by restoring it, named as the server renamed it")
    func restAndUndo() async throws {
        let read = try OwnPlanFixture.body()
        let rested = try OwnPlanFixture.body(thursday: ["sport": "rest", "workout": "Repos", "rest": true])
        let server = StubServer { .json(200, $0.path.hasSuffix("/session") ? rested : read) }
        let model = try model(server)
        await model.load()

        await model.rest(try thursdaySession(model))

        let write = try #require(server.requests.last)
        #expect(write.method == "PUT")
        #expect(try OwnPlanFixture.object(write.body)["day"] as? [String: Bool] == ["rest": true])
        #expect(model.change == .rested(title: Self.easyRun))

        await model.undoLast()

        let restore = try #require(server.requests.last)
        #expect(restore.path == "/api/me/plan/days/\(Self.thursday)/0/restore")
        let expect = try OwnPlanFixture.object(restore.body)["expect"]
        #expect(expect as? [String: String] == ["sport": "rest", "workout": "Repos"])
    }

    @Test(
        "a session edited or added before offers no undo, since a restore would lose more than the last edit",
        arguments: [true, false])
    func noUndoAfterAnEarlierEdit(isAdded: Bool) async throws {
        let mark: [String: Any] = isAdded ? ["added": true] : ["edited": ["workout": "Tempo", "rest": false]]
        let read = try OwnPlanFixture.body(thursday: mark)
        let server = StubServer { _ in .json(200, read) }
        let model = try model(server)
        await model.load()

        await model.write(
            .session(sport: "run", workout: "Easy", durationMinutes: 30, intensity: "Z1"),
            over: try thursdaySession(model))

        #expect(server.requests.last?.method == "PUT")
        #expect(model.change == .rewritten(title: Self.easyRun))
        #expect(!model.canUndo)
    }

    @Test("removing offers no undo")
    func remove() async throws {
        let read = try OwnPlanFixture.body()
        let server = StubServer { _ in .json(200, read) }
        let model = try model(server)
        await model.load()

        await model.remove(try thursdaySession(model))

        #expect(server.requests.last?.path == "/api/me/plan/days/\(Self.thursday)/0/remove")
        #expect(model.change == .removed(title: Self.easyRun, date: try #require(CivilDate(Self.thursday))))
        #expect(!model.canUndo)
    }

    @Test("an edit the plan moved under writes nothing, says so and reads the plan again")
    func planChanged() async throws {
        let read = try OwnPlanFixture.body()
        let refusal = try DraftFixture.refusal(code: "InvalidInput", reason: "session_moved")
        let server = StubServer { $0.method == "GET" ? .json(200, read) : .json(409, refusal) }
        let model = try model(server)
        await model.load()

        await model.rest(try thursdaySession(model))

        #expect(model.refusal == .planChanged)
        #expect(model.change == nil)
        #expect(server.requests.map(\.method) == ["GET", "PUT", "GET"])
        #expect(!model.isWorking)
    }

    @Test(
        "each refusal of a move is told apart, and the plan stays",
        arguments: [
            ("past_date", OwnPlanModel.Refusal.pastDate), ("last_session", .lastSession),
            ("date_full", CivilDate(friday).map { .dateFull($0) } ?? .planChanged),
        ])
    func refusals(reason: String, expected: OwnPlanModel.Refusal) async throws {
        let read = try OwnPlanFixture.body()
        let refusal = try DraftFixture.refusal(code: "InvalidInput", reason: reason)
        let server = StubServer { $0.method == "GET" ? .json(200, read) : .json(422, refusal) }
        let model = try model(server)
        await model.load()
        let before = model.plan

        let friday = try #require(CivilDate(Self.friday))
        await model.move(try thursdaySession(model), to: friday)

        #expect(server.requests.count == 2)
        #expect(model.refusal == expected)
        #expect(model.plan == before)
    }
}
