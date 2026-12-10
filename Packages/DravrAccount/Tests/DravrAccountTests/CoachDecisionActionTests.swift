// ABOUTME: Tests the coach's lock-screen « Valider » / « Garder »: the proposal version sent, and each refusal's result.
// ABOUTME: A changed draft is the platform's 409 proposal_changed; the call goes straight to the server, unnamed.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing
import UserNotifications

@testable import DravrAccount

@Suite("The coach's decision notification")
struct CoachDecisionActionTests {
    private static let decisionRoute = "POST /api/coach/brief/decisions"
    private static let lea = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a105"

    private func tap(_ button: String, athlete: String = lea, proposal: String? = "draft-7:1765000000000")
        -> NotificationTap
    {
        var fields = [
            "v": "1", "notification_id": "n-1", "event": "coach_digest", "screen": "coach", "action": "chat",
            "id": "conv-1", "athlete_user_id": athlete,
        ]
        fields["proposal"] = proposal
        return NotificationTap(
            category: CoachDecisionNotification.categoryIdentifier, choice: .button(button),
            routing: PushRouting(fields: fields))
    }

    @Test("the category carries Valider then Garder, each in the background behind the device's authentication")
    func category() {
        let category = CoachDecisionNotification.category { $0.rawValue.uppercased() }

        #expect(category.identifier == "coach_decision")
        #expect(category.actions.map(\.identifier) == ["validate", "keep"])
        #expect(category.actions.map(\.title) == ["VALIDATE", "KEEP"])
        #expect(category.actions.allSatisfy { $0.options == [.authenticationRequired] })
    }

    @Test("Valider sends the athlete, the call and the proposal version the push named")
    func validate() async throws {
        let harness = try AccountHarness(routes: [Self.decisionRoute: try .capture(200, .coachDecisionValidated)])

        let result = await CoachDecisionActionHandler(session: harness.session).handle(tap("validate"))

        #expect(result == .decided(.validate))
        #expect(harness.server.routes == [Self.decisionRoute])
        let sent = try #require(harness.server.requests.last { $0.route == Self.decisionRoute })
        let body = try #require(try JSONSerialization.jsonObject(with: sent.body) as? [String: String])
        #expect(body == ["athlete_user_id": Self.lea, "decision": "validate", "proposal": "draft-7:1765000000000"])
    }

    @Test(
        "a push with no proposal version decides nothing: the proposal waiting now was never seen",
        arguments: [nil, ""])
    func noProposal(proposal: String?) async throws {
        let harness = try AccountHarness(routes: [Self.decisionRoute: try .capture(200, .coachDecisionValidated)])

        let result = await CoachDecisionActionHandler(session: harness.session).handle(tap("keep", proposal: proposal))

        #expect(result == .ignored)
        #expect(harness.server.requests.isEmpty)
    }

    @Test(
        "a refused decision is the note the digest words, and is never sent again",
        arguments: [
            (409, Fixture.coachDecisionProposalChanged, CoachDecisionActionHandler.Result.conflict),
            (409, Fixture.coachDecisionConflict, .conflict),
            (403, Fixture.coachDecisionNotCoached, .notCoached),
            (404, Fixture.coachDecisionNothingPending, .nothingPending),
        ])
    func refused(status: Int, fixture: Fixture, result: CoachDecisionActionHandler.Result) async throws {
        let harness = try AccountHarness(routes: [Self.decisionRoute: try .capture(status, fixture)])

        #expect(await CoachDecisionActionHandler(session: harness.session).handle(tap("validate")) == result)
        #expect(harness.server.routes.filter { $0 == Self.decisionRoute }.count == 1)
    }

    @Test("a decision that cannot reach the server fails, and is not sent again")
    func unreachable() async throws {
        let harness = try AccountHarness(routes: [Self.decisionRoute: .status(503)])

        #expect(await CoachDecisionActionHandler(session: harness.session).handle(tap("validate")) == .failed)
        #expect(harness.server.routes == [Self.decisionRoute])
    }

    @Test("another category, an unknown button, or a push with no athlete is ignored")
    func ignored() async throws {
        let harness = try AccountHarness(routes: [:])
        let handler = CoachDecisionActionHandler(session: harness.session)

        let other = NotificationTap(category: "check_in", choice: .button("validate"), routing: tap("validate").routing)
        #expect(await handler.handle(other) == .ignored)
        #expect(await handler.handle(tap("snooze")) == .ignored)
        let bare = NotificationTap(category: "coach_decision", choice: .button("keep"), routing: nil)
        #expect(await handler.handle(bare) == .ignored)
        #expect(harness.server.requests.isEmpty)
    }
}
