// ABOUTME: Where a coach's tap on an athlete leads: the room of that one athlete with its lane, or the coach's work thread.
// ABOUTME: Covers the route read from the conversation list and the model that opens it against the scripted routes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@MainActor
@Suite("A coach opens an athlete's room or their own thread about the athlete")
struct AthleteRoomTests {
    nonisolated private static let lea = "11111111-1111-4111-8111-111111111111"
    nonisolated private static let soloGroup = "22222222-2222-4222-8222-222222222222"
    nonisolated private static let teamGroup = "33333333-3333-4333-8333-333333333333"

    @Test("a room whose one athlete is the athlete opens with the lane, its work thread found in the list")
    func soloRoom() throws {
        let list = [
            try row("room-team", group: Self.teamGroup),
            try row("room-lea", group: Self.soloGroup, solo: Self.lea),
            try row("work-lea", subject: Self.lea, subjectGroup: Self.soloGroup),
        ]

        let route = AthleteRoomRoute.of(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.teamGroup, Self.soloGroup], in: list)

        guard case .room(let room, let lane) = route else {
            Issue.record("expected the room, got \(String(describing: route))")
            return
        }
        #expect(room.id == "room-lea")
        #expect(
            lane
                == PrivateLane(
                    athleteUserID: Self.lea, athleteName: "Léa", groupID: Self.soloGroup,
                    workConversationID: "work-lea"))
    }

    @Test("a room of one athlete with no work thread yet leaves the lane to open it on the first private send")
    func soloRoomWithoutWorkThread() throws {
        let list = [try row("room-lea", group: Self.soloGroup, solo: Self.lea)]

        let route = AthleteRoomRoute.of(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.soloGroup], in: list)

        guard case .room(_, let lane) = route else {
            Issue.record("expected the room, got \(String(describing: route))")
            return
        }
        #expect(lane.workConversationID == nil)
    }

    /// A room row that does not qualify as the athlete's room of one athlete.
    struct OtherRoom: Sendable {
        let id: String
        let group: String
        let solo: String?
        let archivedAt: String?
    }

    @Test(
        "a room of several athletes, an archived room or another athlete's room leads to the work thread",
        arguments: [
            OtherRoom(id: "room-team", group: teamGroup, solo: nil, archivedAt: nil),
            OtherRoom(id: "room-archived", group: soloGroup, solo: lea, archivedAt: "2026-11-20T08:00:00Z"),
            OtherRoom(
                id: "room-other", group: soloGroup, solo: "44444444-4444-4444-8444-444444444444", archivedAt: nil),
        ])
    func workThread(room: OtherRoom) throws {
        let list = [try row(room.id, group: room.group, solo: room.solo, archivedAt: room.archivedAt)]

        let route = AthleteRoomRoute.of(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.soloGroup, Self.teamGroup], in: list)

        #expect(route == .workThread(groupID: Self.soloGroup))
    }

    @Test("the unread room the coach never opened is opened, with the lane, instead of the work thread")
    func unopenedUnreadRoom() throws {
        let list = [try row("work-lea", subject: Self.lea, subjectGroup: Self.soloGroup)]

        let route = AthleteRoomRoute.of(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.teamGroup, Self.soloGroup],
            unreadGroupID: Self.soloGroup, in: list)

        #expect(
            route
                == .unopenedRoom(
                    groupID: Self.soloGroup,
                    lane: PrivateLane(
                        athleteUserID: Self.lea, athleteName: "Léa", groupID: Self.soloGroup,
                        workConversationID: "work-lea")))
    }

    @Test("the unread room is looked at first, ahead of another room of the athlete's the roster lists first")
    func unreadRoomFirst() throws {
        let otherSolo = "55555555-5555-4555-8555-555555555555"
        let list = [
            try row("room-first", group: otherSolo, solo: Self.lea),
            try row("room-unread", group: Self.soloGroup, solo: Self.lea),
        ]

        let route = AthleteRoomRoute.of(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [otherSolo, Self.soloGroup],
            unreadGroupID: Self.soloGroup, in: list)

        guard case .room(let room, let lane) = route else {
            Issue.record("expected the unread room, got \(String(describing: route))")
            return
        }
        #expect(room.id == "room-unread")
        #expect(lane.groupID == Self.soloGroup)
        let read = AthleteRoomRoute.of(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [otherSolo, Self.soloGroup], in: list)
        guard case .room(let first, _) = read else {
            Issue.record("expected the first room, got \(String(describing: read))")
            return
        }
        #expect(first.id == "room-first")
    }

    @Test("the model opens the coach's copy of an unread room they never opened, and opens no work thread")
    func opensUnopenedRoom() async throws {
        let service = ScriptedChatService(page: try emptyPage())
        service.queueLists(.success(try list([])))
        let model = AthleteRoomModel(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.soloGroup], unreadGroupID: Self.soloGroup,
            service: service)

        await model.open()

        guard case .opened(let opening) = model.state else {
            Issue.record("the unread room did not open: \(model.state)")
            return
        }
        let held = try Fixture.groupRoomHeld.decode(Conversation.self)
        #expect(opening.address.conversationID == held.id)
        #expect(opening.address.isRoom)
        #expect(opening.lane?.groupID == Self.soloGroup)
        #expect(!opening.isWorkThread)
        #expect(
            service.calls == [
                .conversations(limit: ConversationList.largestPage), .roomConversation(groupID: Self.soloGroup),
            ])
    }

    @Test("an athlete in none of the coach's groups has no route")
    func noGroup() throws {
        #expect(AthleteRoomRoute.of(athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [], in: []) == nil)
    }

    @Test("an athlete whose groups are not known yet is found by the room or the work thread naming them")
    func groupsFromTheList() throws {
        let room = try row("room-lea", group: Self.soloGroup, solo: Self.lea)
        let work = try row("work-lea", subject: Self.lea, subjectGroup: Self.teamGroup)

        let inRoom = AthleteRoomRoute.of(athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [], in: [work, room])
        let inThread = AthleteRoomRoute.of(athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [], in: [work])

        guard case .room(let opened, _) = inRoom else {
            Issue.record("the room naming the athlete was not found: \(String(describing: inRoom))")
            return
        }
        #expect(opened.id == "room-lea")
        #expect(inThread == .workThread(groupID: Self.teamGroup))
    }

    @Test("the model opens the coach's thread about an athlete with no room of their own")
    func opensWorkThread() async throws {
        let service = ScriptedChatService(page: try emptyPage())
        service.queueLists(.success(try Fixture.coachRoomsList.decode(ConversationList.self)))
        let thread = try Fixture.coachAthleteThread.decode(Conversation.self)
        let model = AthleteRoomModel(
            athleteUserID: try #require(thread.subjectUserID), athleteName: "Adam Thibault",
            groupIDs: [capturedGroupID], service: service)

        await model.open()

        guard case .opened(let opening) = model.state else {
            Issue.record("the work thread did not open: \(model.state)")
            return
        }
        #expect(opening.isWorkThread)
        #expect(opening.address.conversationID == thread.id)
        #expect(opening.address.title == "Adam Thibault")
        #expect(opening.address.groupID == nil)
        #expect(
            service.calls == [
                .conversations(limit: ConversationList.largestPage),
                .athleteThread(athleteUserID: try #require(thread.subjectUserID), groupID: capturedGroupID),
            ])
    }

    @Test("the model opens the room of one athlete without opening any thread")
    func opensRoom() async throws {
        let service = ScriptedChatService(page: try emptyPage())
        let rows = [try row("room-lea", group: Self.soloGroup, solo: Self.lea)]
        service.queueLists(.success(try list(rows)))
        let model = AthleteRoomModel(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.soloGroup], service: service)

        await model.open()

        guard case .opened(let opening) = model.state else {
            Issue.record("the room did not open: \(model.state)")
            return
        }
        #expect(opening.address.conversationID == "room-lea")
        #expect(opening.address.groupID == Self.soloGroup)
        #expect(opening.lane?.athleteUserID == Self.lea)
        #expect(service.calls == [.conversations(limit: ConversationList.largestPage)])
    }

    @Test("a refused work thread fails the opening, and opening again asks again")
    func refused() async throws {
        let service = ScriptedChatService(page: try emptyPage())
        service.queueLists(.success(try list([])), .success(try list([])))
        let refusal = APIError.server(ServerError(status: 403, code: .permissionDenied, message: "revoked"))
        service.answerAthleteThread(.failure(refusal))
        let model = AthleteRoomModel(
            athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [Self.soloGroup], service: service)

        await model.open()
        #expect(model.state == .failed(refusal))

        let thread = try Fixture.coachAthleteThread.decode(Conversation.self)
        service.answerAthleteThread(.success(thread))
        await model.open()
        guard case .opened(let opening) = model.state else {
            Issue.record("opening again did not open the work thread: \(model.state)")
            return
        }
        #expect(opening.isWorkThread)
        #expect(opening.address.conversationID == thread.id)
        #expect(service.calls.count == 4)
    }

    @Test("an athlete the coach's conversations place in no group of theirs opens nothing, and says so")
    func notInCoachGroups() async throws {
        let service = ScriptedChatService(page: try emptyPage())
        service.queueLists(.success(try list([])))
        let model = AthleteRoomModel(athleteUserID: Self.lea, athleteName: "Léa", groupIDs: [], service: service)

        await model.open()

        #expect(model.state == .notInCoachGroups)
        #expect(service.calls == [.conversations(limit: ConversationList.largestPage)])
    }

    // MARK: - Rows

    /// A row of the conversation list in the shape `GET /api/chat/conversations` answers it.
    private func row(
        _ id: String, group: String? = nil, solo: String? = nil, subject: String? = nil, subjectGroup: String? = nil,
        archivedAt: String? = nil
    ) throws -> ConversationSummary {
        var fields: [String: Any] = [
            "id": id, "title": id, "model": "sonnet", "message_count": 0, "total_tokens": 0,
            "personal": false, "unread_count": 0, "created_at": "2026-11-26T08:00:00Z",
            "updated_at": "2026-11-26T08:00:00Z",
        ]
        fields["group_id"] = group
        fields["group_name"] = group.map { _ in "Group" }
        fields["subject_user_id"] = subject
        fields["subject_group_id"] = subjectGroup
        fields["archived_at"] = archivedAt
        fields["solo_athlete"] = solo.map { ["user_id": $0, "display_name": "Léa"] }
        let data = try JSONSerialization.data(withJSONObject: fields)
        return try WireCoding.makeDecoder().decode(ConversationSummary.self, from: data)
    }

    private func list(_ rows: [ConversationSummary]) throws -> ConversationList {
        ConversationList(conversations: rows, total: rows.count)
    }
}
