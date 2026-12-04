// ABOUTME: Tests the athlete's read of their coach relationship against the captured group, sharing and consents.
// ABOUTME: The captures are the seeded coached athlete's answers for their group.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Coach relationship")
@MainActor
struct CoachRelationshipTests {
    private static let groupID = "b4b0d3a0-5b2e-5dcc-a4d6-f30b137c5e89"
    private static let groupPath = "/api/groups/\(groupID)"

    @Test("the group, the sharing and the consents load as one relationship")
    func loadsRelationship() async throws {
        let harness = try AccountHarness(routes: [
            "GET \(Self.groupPath)": try .capture(200, .group),
            "GET \(Self.groupPath)/members/me/coach-sharing": try .capture(200, .coachSharing),
            "GET \(Self.groupPath)/members/me/coach-consents": try .capture(200, .coachConsents),
        ])
        let model = CoachRelationshipModel(session: harness.session, groupID: Self.groupID)
        await model.load()
        let relationship = try #require(model.relationship.value)
        #expect(relationship.hasCoach)
        #expect(relationship.group.name == "Tri — longue distance")
        #expect(relationship.group.coachDisplayName == "Coach Home")
        #expect(relationship.group.isActive)
        #expect(relationship.sharing.consent)
        #expect(relationship.sharing.assistantNoticeDue)
        let consents = relationship.consents
        #expect(consents.calendarWrite == CoachConsent(granted: false, answeredAt: nil, supported: true))
        #expect(consents.missedSessionCheck.granted)
        #expect(consents.missedSessionNoticeDue)
        #expect(consents.routineDetectionNoticeDue)
        #expect(!consents.wellnessNoticeDue)
        #expect(consents.wellnessReadSkipped == nil)
        #expect(consents.sensitiveRecordsReadUntil == nil)
    }

    @Test("a failed part leaves the relationship unloaded and says why")
    func failedPart() async throws {
        let harness = try AccountHarness(routes: [
            "GET \(Self.groupPath)": try .capture(200, .group)
        ])
        let model = CoachRelationshipModel(session: harness.session, groupID: Self.groupID)
        await model.load()
        #expect(model.relationship.value == nil)
        #expect(model.relationship.error?.apiError?.status == 404)
    }

    @Test("the captured record of the coach's reads decodes, newest first, with the retention")
    func coachReads() async throws {
        let harness = try AccountHarness(routes: [
            "GET \(Self.groupPath)/members/me/coach-reads": try .capture(200, .coachReads)
        ])
        let model = CoachRelationshipModel(session: harness.session, groupID: Self.groupID)
        await model.loadReads(limit: 20)
        let record = try #require(model.reads.value)
        #expect(record.retentionMonths == 12)
        #expect(record.reads.map(\.tool) == ["plan_view", "roster"])
        let newest = try #require(record.reads.first)
        #expect(newest.coachName == "Coach Home")
        #expect(newest.dataClass == "training")
        #expect(!newest.servedToAssistant)
        #expect(!newest.supportRead)
        #expect(abs(newest.readAt.timeIntervalSince1970 - 1_795_877_063.463_73) < 0.001)
        #expect(record.reads[1].readAt < newest.readAt)
        #expect(harness.server.requests.first?.query == ["limit": "20"])
    }

    @Test("an account the server holds no invite for reads as none held")
    func noHeldInvite() async throws {
        let harness = try AccountHarness(routes: ["GET /api/user/group-invite": try .capture(200, .groupInvite)])
        let model = HeldInviteModel(session: harness.session)
        await model.load()
        #expect(model.invite.value == HeldInvite(held: nil))
        #expect(model.invite.error == nil)
    }

    @Test("an id that could change the route is refused before any request")
    func refusesUnsafeID() async throws {
        let harness = try AccountHarness(routes: [:])
        let model = CoachRelationshipModel(session: harness.session, groupID: "../admin")
        await model.load()
        #expect(model.relationship.error == .api(.invalidRequest(path: "/api/groups/")))
        #expect(harness.server.requests.isEmpty)
    }
}
