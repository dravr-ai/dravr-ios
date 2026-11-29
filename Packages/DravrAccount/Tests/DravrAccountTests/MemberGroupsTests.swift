// ABOUTME: Tests the person's list of groups against the captured GET /api/groups/mine answers.
// ABOUTME: Covers the coach rows Settings draws from it: a coached group, the person's own group as its coach, none.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Member groups")
@MainActor
struct MemberGroupsTests {
    private static let route = "GET /api/groups/mine"
    /// The captured athlete's coach, `coach_user_id` in `groups-mine`.
    private static let coachID = "8e143676-681c-4726-a150-de5fad1940d2"
    /// The captured athlete, who reads the list.
    private static let athleteID = "4e0dffce-e813-45a3-88f3-f651e8850e8e"

    @Test("the captured list loads in one request, each group with its coach")
    func loadsGroups() async throws {
        let harness = try AccountHarness(routes: [Self.route: try .capture(200, .groupsMine)])
        let model = MemberGroupsModel(session: harness.session)
        #expect(model.groups.isIdle)
        await model.load()
        let groups = try #require(model.groups.value).groups
        #expect(groups.count == 1)
        let group = try #require(groups.first)
        #expect(group.id == "388cf181-48b3-5451-ace7-a53a264f36bb")
        #expect(group.name == "Course — marathon")
        #expect(group.coachUserID == Self.coachID)
        #expect(group.coachDisplayName == "Coach Home")
        #expect(harness.server.routes == [Self.route])
    }

    @Test("settings names the coach of each group someone else coaches, in the server's order")
    func coachedRows() throws {
        let list = try WireCoding.makeDecoder().decode(MemberGroups.self, from: try Fixture.groupsMine.data())
        let rows = list.coached(viewerID: Self.athleteID)
        #expect(rows.map(\.coach) == ["Coach Home"])
        #expect(rows.map(\.group.name) == ["Course — marathon"])
    }

    @Test("a group with no coach, a coach with no account and the reader's own group name no coach")
    func uncoachedRows() {
        let list = MemberGroups(groups: [
            MemberGroup(id: "g-1", name: "No coach", coachUserID: nil, coachDisplayName: nil),
            MemberGroup(id: "g-2", name: "Coach gone", coachUserID: "c-2", coachDisplayName: nil),
            MemberGroup(id: "g-3", name: "Mine", coachUserID: "viewer", coachDisplayName: "Me"),
            MemberGroup(id: "g-4", name: "Coached", coachUserID: "c-4", coachDisplayName: "Marc"),
        ])
        let rows = list.coached(viewerID: "viewer")
        #expect(rows.map(\.group.id) == ["g-4"])
        #expect(rows.map(\.coach) == ["Marc"])
    }

    @Test("a person in no group loads an empty list, not a failure")
    func noGroups() async throws {
        let harness = try AccountHarness(routes: [Self.route: try .capture(200, .groupsMineEmpty)])
        let model = MemberGroupsModel(session: harness.session)
        await model.load()
        #expect(model.groups.value == MemberGroups(groups: []))
        #expect(model.groups.error == nil)
    }

    @Test("a list the server does not answer stays unloaded and says why")
    func failure() async throws {
        let harness = try AccountHarness(routes: [:])
        let model = MemberGroupsModel(session: harness.session)
        await model.load()
        #expect(model.groups.value == nil)
        #expect(model.groups.error?.apiError?.status == 404)
        #expect(!model.groups.isLoading)
    }
}
