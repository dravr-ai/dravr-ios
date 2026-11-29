// ABOUTME: Tests what home is for each conversation list a live server answered, and how the home store reads it.
// ABOUTME: One thread is the root, several make the list, none leaves home empty; a failed refresh keeps what is shown.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Testing

/// A conversation list decoded from a body the test writes, for the shapes no capture holds.
private func list(_ json: String) throws -> ConversationList {
    try WireCoding.makeDecoder().decode(ConversationList.self, from: Data(json.utf8))
}

/// A capture's list with its rows rewritten by `edit`; a row `edit` returns `nil` for is dropped.
private func rewritten(_ fixture: Fixture, _ edit: ([String: Any]) -> [String: Any]?) throws -> ConversationList {
    let document = try #require(try JSONSerialization.jsonObject(with: fixture.data()) as? [String: Any])
    let rows = try #require(document["conversations"] as? [[String: Any]]).compactMap(edit)
    let body = try JSONSerialization.data(withJSONObject: ["conversations": rows, "total": rows.count])
    return try WireCoding.makeDecoder().decode(ConversationList.self, from: body)
}

/// A capture's list with `archived_at` set on every row, the way `/reset` leaves a thread.
private func archived(_ fixture: Fixture) throws -> ConversationList {
    try rewritten(fixture) { row in
        var row = row
        row["archived_at"] = "2026-11-28T10:00:00Z"
        return row
    }
}

private let emptyList = #"{"conversations":[],"total":0}"#

@Suite("Home")
struct HomeLayoutTests {
    @Test("one room is home itself, named by its group")
    func oneRoom() throws {
        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        let room = try #require(rooms.conversations.first)
        let layout = ThreadHome.layout(list: rooms, personal: nil)
        #expect(layout == .thread(ThreadAddress(room)))
        guard case .thread(let address) = layout else {
            return
        }
        #expect(address.title == room.groupName)
        #expect(address.groupID == room.groupID)
        #expect(address.isRoom)
        #expect(address.agentTitle == room.agentTitle)
    }

    @Test("the personal thread alone is home itself")
    func personalOnly() throws {
        // No capture lists the personal thread alone; this one, with its room row dropped, does.
        let threads = try rewritten(.roomsListAfterSend) { row in row["group_id"] is String ? nil : row }
        #expect(threads.conversations.count == 1)
        guard case .thread(let address) = ThreadHome.layout(list: threads, personal: nil) else {
            Issue.record("the personal thread alone did not become home")
            return
        }
        #expect(address.isPersonal)
        #expect(!address.isRoom)
    }

    @Test("several threads make the list, rooms and the personal thread in the server's order")
    func severalThreads() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        #expect(ThreadHome.layout(list: threads, personal: nil) == .threads(threads.conversations))
        #expect(threads.conversations.map(\.personal) == [false, true])
    }

    @Test("home's rooms are its group threads, the personal thread left out")
    func rooms() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        let layout = ThreadHome.layout(list: threads, personal: nil)
        let roomGroups = threads.conversations.filter { !$0.personal }.map(\.groupID)
        #expect(layout.rooms.map(\.groupID) == roomGroups)
        let everyRoom = layout.rooms.allSatisfy(\.isRoom)
        #expect(everyRoom)
        let one = ThreadHome.layout(list: try Fixture.roomsList.decode(ConversationList.self), personal: nil)
        #expect(one.rooms.count == 1)
        #expect(HomeLayout.noThread.rooms.isEmpty)
    }

    @Test("a coach's thread about an athlete is not one of the person's threads")
    func subjectThreadLeftOut() throws {
        let coach = try Fixture.coachRoomsList.decode(ConversationList.self)
        let threads = ThreadHome.threads(in: coach)
        #expect(threads.count == coach.conversations.count - 1)
        #expect(threads.allSatisfy { $0.subjectUserID == nil })
    }

    @Test("an archived thread is not one of the person's threads")
    func archivedLeftOut() throws {
        #expect(ThreadHome.threads(in: try archived(.athleteRoomsList)).isEmpty)
        #expect(ThreadHome.layout(list: try archived(.athleteRoomsList), personal: nil) == .noThread)
    }

    @Test("with no thread listed, the personal thread the server resolved is home")
    func resolvedPersonal() throws {
        let conversation = try #require(try Self.personal())
        #expect(
            ThreadHome.layout(list: try list(emptyList), personal: conversation)
                == .thread(ThreadAddress(conversation)))
    }

    @Test("no room and no personal thread leave home with no thread")
    func noThread() throws {
        #expect(ThreadHome.layout(list: try list(emptyList), personal: nil) == .noThread)
    }

    /// The personal thread of the `personal-after-send` capture.
    static func personal() throws -> Conversation? {
        struct Answer: Decodable { let conversation: Conversation? }
        return try Fixture.personal.decode(Answer.self).conversation
    }
}

@Suite("Home store")
@MainActor
struct HomeStoreTests {
    private func service() throws -> ScriptedChatService {
        ScriptedChatService(page: try Fixture.messagesEmpty.decode(MessagePage.self))
    }

    @Test("a listed thread decides home without asking for the personal thread")
    func listedThread() async throws {
        let service = try service()
        let home = HomeStore(service: service)

        await home.load()

        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        #expect(home.state == .loaded(ThreadHome.layout(list: rooms, personal: nil)))
        #expect(service.calls == [.conversations(limit: HomeStore.listPageSize)])
    }

    @Test("an empty list asks the server for the personal thread")
    func emptyListAsksPersonal() async throws {
        let service = try service()
        service.queueLists(.success(try list(emptyList)))
        let conversation = try #require(try HomeLayoutTests.personal())
        service.answerPersonal(.success(conversation))
        let home = HomeStore(service: service)

        await home.load()

        #expect(home.state == .loaded(.thread(ThreadAddress(conversation))))
        #expect(service.calls == [.conversations(limit: HomeStore.listPageSize), .personal])
    }

    @Test("a failed first read is shown, and loading again recovers")
    func failedFirstRead() async throws {
        let service = try service()
        service.queueLists(.failure(.transport(.offline)))
        let home = HomeStore(service: service)

        await home.load()
        #expect(home.state == .failed(.transport(.offline)))

        await home.load()
        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        #expect(home.state == .loaded(ThreadHome.layout(list: rooms, personal: nil)))
    }

    @Test("a failed refresh keeps the home shown and says why")
    func failedRefresh() async throws {
        let service = try service()
        let home = HomeStore(service: service)
        await home.load()
        let shown = home.state

        service.queueLists(.failure(.transport(.timedOut)))
        await home.refresh()

        #expect(home.state == shown)
        #expect(home.refreshError == .transport(.timedOut))
    }

    @Test("a refresh that finds a second thread turns home into the list")
    func refreshFindsSecondThread() async throws {
        let service = try service()
        let home = HomeStore(service: service)
        await home.load()

        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        service.queueLists(.success(threads))
        await home.refresh()

        #expect(home.state == .loaded(.threads(threads.conversations)))
        #expect(home.refreshError == nil)
    }

    @Test("refresh does nothing before home has been read once")
    func refreshBeforeLoad() async throws {
        let service = try service()
        let home = HomeStore(service: service)

        await home.refresh()

        #expect(home.state == .idle)
        #expect(service.calls.isEmpty)
    }
}

@Suite("A thread's header names its room or its agent")
struct ThreadSubtitleTests {
    private func address(title: String, groupID: String?) -> ThreadAddress {
        ThreadAddress(conversationID: "c", groupID: groupID, title: title, agentTitle: nil, isPersonal: groupID == nil)
    }

    @Test("a room names how many people are in it, once its roster is read")
    func roomMembers() {
        let room = address(title: "TrainingPeaks Squad", groupID: "g")
        #expect(
            ThreadSubtitle(address: room, agentName: "TrainingPeaks Squad Agent", memberCount: 15)
                == .members(count: 15))
        #expect(
            ThreadSubtitle(address: room, agentName: "TrainingPeaks Squad Agent", memberCount: 0)
                == .agent(name: "TrainingPeaks Squad Agent"))
    }

    @Test("a room with a human coach names the coach and the agent, whatever its size")
    func roomCoach() {
        let room = address(title: "TrainingPeaks Squad", groupID: "g")
        #expect(
            ThreadSubtitle(address: room, agentName: "Dravr", memberCount: 2, coachName: "Marc")
                == .coachAndAgent(coach: "Marc", agent: "Dravr"))
        #expect(
            ThreadSubtitle(address: room, agentName: "Dravr", memberCount: 6, coachName: "") == .members(count: 6))
        let personal = address(title: "Spring half", groupID: nil)
        #expect(
            ThreadSubtitle(address: personal, agentName: "Dravr", memberCount: 0, coachName: "Marc")
                == .agent(name: "Dravr"))
    }

    @Test("a thread titled with its agent's name says only that it is an agent, never the name twice")
    func titleIsTheAgent() {
        let personal = address(title: "Ultra-Trail Agent", groupID: nil)
        #expect(ThreadSubtitle(address: personal, agentName: "Ultra-Trail Agent", memberCount: 0) == .agentRole)
        #expect(ThreadSubtitle(address: personal, agentName: " ultra-trail agent", memberCount: 0) == .agentRole)
    }

    @Test("a thread whose title is not its agent's name names the agent")
    func namedAgent() {
        let topic = address(title: "Spring half", groupID: nil)
        #expect(
            ThreadSubtitle(address: topic, agentName: "Ultra-Trail Agent", memberCount: 0)
                == .agent(name: "Ultra-Trail Agent"))
    }
}
