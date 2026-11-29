// ABOUTME: Tests the read of the group behind a room against the captured group, and its failure.
// ABOUTME: The capture is the seeded coached athlete's group, whose coach and agent a room header names.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Room group")
@MainActor
struct RoomGroupTests {
    private static let groupID = "b4b0d3a0-5b2e-5dcc-a4d6-f30b137c5e89"

    @Test("the group loads with its coach and its agent, in one request")
    func loadsGroup() async throws {
        let harness = try AccountHarness(routes: ["GET /api/groups/\(Self.groupID)": try .capture(200, .group)])
        let model = RoomGroupModel(session: harness.session, groupID: Self.groupID)
        #expect(model.group.isIdle)
        await model.load()
        let group = try #require(model.group.value)
        #expect(group.coachDisplayName == "Coach Home")
        #expect(group.agentTitle == "Tri — longue distance Agent")
        #expect(harness.server.requests.count == 1)
    }

    @Test("a group the server does not answer leaves the room unnamed and says why")
    func failure() async throws {
        let harness = try AccountHarness(routes: [:])
        let model = RoomGroupModel(session: harness.session, groupID: Self.groupID)
        await model.load()
        #expect(model.group.value == nil)
        #expect(model.group.error?.apiError?.status == 404)
        #expect(!model.group.isLoading)
    }
}
