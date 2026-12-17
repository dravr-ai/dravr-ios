// ABOUTME: The health check and the training setting: what each sends, when, and what a refusal leaves on screen.
// ABOUTME: The bodies have the shapes dravr-platform's `routes/onboarding.rs` reads and writes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization
import Testing

@testable import DravrAccount

@MainActor
@Suite("Health check and the training setting")
struct HealthCheckTests {
    private static let questionsRoute = "GET /api/me/parq"
    private static let answersRoute = "POST /api/me/parq"
    private static let stepRoute = "PUT /api/me/onboarding/steps/parq"
    nonisolated private static let trainsRoute = "PUT /api/me/trains"
    private static let statusRoute = "GET /api/me/onboarding-status"

    private static func json(_ object: Any, status: Int = 200) throws -> StubResponse {
        StubResponse(status: status, body: try JSONSerialization.data(withJSONObject: object))
    }

    private static func questions() throws -> StubResponse {
        try json([
            "questions": [
                ["id": "heart_condition", "text": "Has a doctor ever said you have a heart condition?"],
                ["id": "medication", "text": "Are you taking prescribed medication for a chronic condition?"],
            ]
        ])
    }

    /// The onboarding status with the two answers over the captured one.
    private static func status(trains: Bool, parq: String? = nil) throws -> StubResponse {
        let captured = try JSONSerialization.jsonObject(with: try Fixture.onboardingStatus.data())
        var body = try #require(captured as? [String: Any])
        body["trains"] = trains
        body["self_coached"] = true
        if let parq {
            let steps = body["steps"] as? [[String: Any]] ?? []
            body["steps"] = steps + [["step_id": "parq", "status": parq]]
        }
        return try json(body)
    }

    private static func sent(_ server: StubServer, _ route: String) throws -> NSDictionary {
        let request = try #require(server.requests.last { $0.route == route })
        return try #require(request.jsonBody) as NSDictionary
    }

    @Test("« none apply » sends a no to every question, then records the step")
    func none() async throws {
        let harness = try AccountHarness(routes: [
            Self.questionsRoute: try Self.questions(), Self.answersRoute: try Self.json(["flags_raised": 0]),
            Self.stepRoute: .status(204),
        ])
        let check = HealthCheckModel(session: harness.session)
        await check.load()
        #expect(await check.submitNone())
        #expect(harness.server.requests.map(\.route) == [Self.questionsRoute, Self.answersRoute, Self.stepRoute])
        let answers = [["id": "heart_condition", "yes": false], ["id": "medication", "yes": false]]
        #expect(try Self.sent(harness.server, Self.answersRoute) == ["answers": answers] as NSDictionary)
        #expect(try Self.sent(harness.server, Self.stepRoute) == ["status": "complete"] as NSDictionary)
    }

    @Test("answers are sent only once every question has one")
    func each() async throws {
        let harness = try AccountHarness(routes: [
            Self.questionsRoute: try Self.questions(), Self.answersRoute: try Self.json(["flags_raised": 1]),
            Self.stepRoute: .status(204),
        ])
        let check = HealthCheckModel(session: harness.session)
        await check.load()
        check.answerEach()
        check.answer("medication", yes: true)
        #expect(!check.isComplete)
        #expect(check.hasYes)
        #expect(await check.submit() == false)
        #expect(harness.server.requests.map(\.route) == [Self.questionsRoute])

        check.answer("heart_condition", yes: false)
        #expect(check.isComplete)
        #expect(await check.submit())
        let answers = [["id": "heart_condition", "yes": false], ["id": "medication", "yes": true]]
        #expect(try Self.sent(harness.server, Self.answersRoute) == ["answers": answers] as NSDictionary)
    }

    @Test("going back to « none apply » forgets the answers given")
    func back() async throws {
        let harness = try AccountHarness(routes: [Self.questionsRoute: try Self.questions()])
        let check = HealthCheckModel(session: harness.session)
        await check.load()
        check.answerEach()
        check.answer("medication", yes: true)
        check.backToNone()
        #expect(!check.isAnsweringEach)
        #expect(check.answers.isEmpty)
        #expect(!check.hasYes)
    }

    @Test("answers the server refused are kept, the step is not recorded, and the failure is said")
    func refused() async throws {
        let harness = try AccountHarness(routes: [
            Self.questionsRoute: try Self.questions(), Self.answersRoute: .status(500), Self.stepRoute: .status(204),
        ])
        let check = HealthCheckModel(session: harness.session)
        await check.load()
        check.answerEach()
        check.answer("heart_condition", yes: false)
        check.answer("medication", yes: true)
        #expect(await check.submit() == false)
        #expect(check.saving.error != nil)
        #expect(check.answers == ["heart_condition": false, "medication": true])
        #expect(!harness.server.requests.contains { $0.route == Self.stepRoute })
    }

    @Test("questions that could not be read send nothing")
    func unread() async throws {
        let harness = try AccountHarness(routes: [Self.questionsRoute: .status(500)])
        let check = HealthCheckModel(session: harness.session)
        await check.load()
        #expect(check.questions.error != nil)
        #expect(await check.submitNone() == false)
        #expect(harness.server.requests.map(\.route) == [Self.questionsRoute])
    }

    @Test("the training setting sends the answer and reads the status again")
    func trains() async throws {
        let harness = try AccountHarness(routes: [
            Self.trainsRoute: try Self.json(["trains": true]), Self.statusRoute: try Self.status(trains: true),
        ])
        let profile = ProfileModel(session: harness.session)
        #expect(await profile.setTrains(true))
        #expect(harness.server.requests.map(\.route) == [Self.trainsRoute, Self.statusRoute])
        #expect(try Self.sent(harness.server, Self.trainsRoute) == ["trains": true] as NSDictionary)
        #expect(profile.onboarding.value?.trains == true)
    }

    @Test("a stored answer shows at once, though the status read after it fails")
    func trainsStoredThenUnread() async throws {
        let answers = Mutex([try Self.status(trains: false), .status(503)])
        let stored = try Self.json(["trains": true])
        let harness = try AccountHarness { request in
            request.route == Self.trainsRoute ? stored : answers.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] }
        }
        let profile = ProfileModel(session: harness.session)
        await profile.load()
        #expect(!profile.servesTraining)

        #expect(await profile.setTrains(true))

        #expect(profile.onboarding.error != nil)
        #expect(profile.onboarding.value?.trains == true)
        #expect(profile.servesTraining)
        #expect(profile.onboarding.value?.owesHealthCheck == true)
    }

    @Test("a refused training setting keeps the answer the server holds")
    func trainsRefused() async throws {
        let refusal = try Self.json(
            ["code": "PermissionDenied", "message": "no", "details": ["reason": "not_a_coach"]], status: 403)
        let harness = try AccountHarness(routes: [
            Self.trainsRoute: refusal, Self.statusRoute: try Self.status(trains: false),
        ])
        let profile = ProfileModel(session: harness.session)
        await profile.load()
        #expect(await profile.setTrains(true) == false)
        #expect(profile.saving.error != nil)
        #expect(profile.onboarding.value?.trains == false)
    }

    @Test(
        "the health check is owed by a person who trains and never completed it",
        arguments: [
            (true, String?.none, true), (true, "skipped", true), (true, "complete", false), (false, nil, false),
        ])
    func owed(trains: Bool, parq: String?, owed: Bool) async throws {
        let harness = try AccountHarness(routes: [Self.statusRoute: try Self.status(trains: trains, parq: parq)])
        let profile = ProfileModel(session: harness.session)
        await profile.load()
        #expect(profile.onboarding.value?.owesHealthCheck == owed)
    }
}
