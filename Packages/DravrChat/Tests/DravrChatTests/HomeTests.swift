// ABOUTME: Tests what home is for each conversation list a live server answered, and how the home store reads it.
// ABOUTME: One thread is the root, several make the list, none leaves home empty; a failed refresh keeps what is shown.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Synchronization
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

/// The answers `GET /api/groups/mine` gives in turn, the last one repeated once the others are used.
private final class GroupAnswers: Sendable {
    private let answers: Mutex<[Result<[String], APIError>]>

    init(_ answers: [Result<[String], APIError>]) {
        self.answers = Mutex(answers)
    }

    func next() throws(APIError) -> [String] {
        try answers.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] }.get()
    }
}

/// A person in no group: home opens no room.
private let noGroups: @Sendable () async throws(APIError) -> [String] = { [] }

@Suite("Home")
struct HomeLayoutTests {
    @Test("one room is home itself, named by its group")
    func oneRoom() throws {
        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        let room = try #require(rooms.conversations.first)
        let layout = ThreadHome.layout(list: rooms)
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
        guard case .thread(let address) = ThreadHome.layout(list: threads) else {
            Issue.record("the personal thread alone did not become home")
            return
        }
        #expect(address.isPersonal)
        #expect(!address.isRoom)
    }

    @Test("several threads make the list, rooms and the personal thread in the server's order")
    func severalThreads() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        #expect(ThreadHome.layout(list: threads) == .threads(threads.conversations))
        #expect(threads.conversations.map(\.personal) == [false, true])
    }

    @Test("home's rooms are its group threads, the personal thread left out")
    func rooms() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        let layout = ThreadHome.layout(list: threads)
        let roomGroups = threads.conversations.filter { !$0.personal }.map(\.groupID)
        #expect(layout?.rooms.map(\.groupID) == roomGroups)
        let everyRoom = layout?.rooms.allSatisfy(\.isRoom) == true
        #expect(everyRoom)
        let one = ThreadHome.layout(list: try Fixture.roomsList.decode(ConversationList.self))
        #expect(one?.rooms.count == 1)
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
        #expect(ThreadHome.layout(list: try archived(.athleteRoomsList)) == nil)
    }

    @Test("a list with no thread leaves home to the personal thread")
    func noThreadListed() throws {
        #expect(ThreadHome.layout(list: try list(emptyList)) == nil)
    }

    @Test("a conversation a turn moved the person to is found in the list by its id")
    func rotationAddress() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        let personal = try #require(threads.conversations.first { $0.personal })
        #expect(ThreadHome.address(of: personal.id, in: threads) == ThreadAddress(personal))
        #expect(ThreadHome.address(of: "not-listed", in: threads) == nil)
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
        let home = HomeStore(service: service, memberGroupIDs: noGroups)

        await home.load()

        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        #expect(home.state == .loaded(try #require(ThreadHome.layout(list: rooms))))
        #expect(service.calls == [.conversations(limit: ConversationList.largestPage)])
    }

    @Test("the unread messages of the person's threads are counted, an archived thread's left out")
    func countsUnread() async throws {
        let service = try service()
        var archivedOne = false
        let list = try rewritten(.athleteRoomsList) { row in
            var row = row
            row["unread_count"] = 2
            if archivedOne {
                return row
            }
            archivedOne = true
            row["archived_at"] = "2026-12-01T00:00:00Z"
            return row
        }
        service.queueLists(.success(list))
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
        #expect(home.unreadCount == 0)

        await home.load()

        #expect(home.unreadCount == 2 * (list.conversations.count - 1))
    }

    @Test("a group the person is a member of with no row in the list has its room opened, then home is read again")
    func opensAnUnfiledRoom() async throws {
        let service = try service()
        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        let groupID = try #require(rooms.conversations.first?.groupID)
        service.queueLists(.success(try list(emptyList)), .success(rooms))
        let home = HomeStore(service: service, memberGroupIDs: { [groupID] })

        await home.load()

        #expect(home.state == .loaded(try #require(ThreadHome.layout(list: rooms))))
        #expect(
            service.calls == [
                .conversations(limit: ConversationList.largestPage), .roomConversation(groupID: groupID),
                .conversations(limit: ConversationList.largestPage),
            ])
    }

    @Test("a group whose room the list holds, archived or not, opens nothing")
    func heldRoomOpensNothing() async throws {
        let service = try service()
        let rooms = try archived(.roomsList)
        let groupID = try #require(rooms.conversations.first?.groupID)
        service.queueLists(.success(rooms))
        let conversation = try #require(try HomeLayoutTests.personal())
        service.answerPersonal(.success(PersonalThread(conversation: conversation, agentTitle: nil)))
        let home = HomeStore(service: service, memberGroupIDs: { [groupID] })

        await home.load()

        #expect(!service.calls.contains(.roomConversation(groupID: groupID)))
        #expect(service.calls.first == .conversations(limit: ConversationList.largestPage))
    }

    @Test("groups that cannot be read fail the first read, and loading again tries again")
    func groupsUnreadable() async throws {
        let service = try service()
        let answers = GroupAnswers([.failure(.transport(.offline)), .success([])])
        let home = HomeStore(service: service) { () async throws(APIError) -> [String] in
            try answers.next()
        }

        await home.load()
        #expect(home.state == .failed(.transport(.offline)))

        await home.load()
        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        #expect(home.state == .loaded(try #require(ThreadHome.layout(list: rooms))))
    }

    @Test("an empty list asks the server for the personal thread")
    func emptyListAsksPersonal() async throws {
        let service = try service()
        service.queueLists(.success(try list(emptyList)))
        let conversation = try #require(try HomeLayoutTests.personal())
        let thread = PersonalThread(conversation: conversation, agentTitle: "Road Running Agent")
        service.answerPersonal(.success(thread))
        let home = HomeStore(service: service, memberGroupIDs: noGroups)

        await home.load()

        #expect(home.state == .loaded(.thread(ThreadAddress(thread))))
        #expect(service.calls == [.conversations(limit: ConversationList.largestPage), .personal])
    }

    @Test("a person with no thread at all lands in the personal thread a topic opens for them")
    func noThreadOpensPersonal() async throws {
        let service = try service()
        service.queueLists(.success(try list(emptyList)))
        let home = HomeStore(service: service, memberGroupIDs: noGroups)

        await home.load()

        let opened = try Fixture.personalTopicOpened.decode(OpenedTopic.self).conversation
        #expect(home.state == .loaded(.thread(ThreadAddress(opened))))
        #expect(opened.personal)
        #expect(
            service.calls == [.conversations(limit: ConversationList.largestPage), .personal, .openPersonalTopic])
    }

    @Test("a topic that cannot be opened is the failed first read, and loading again tries again")
    func openTopicFails() async throws {
        let service = try service()
        service.queueLists(.success(try list(emptyList)), .success(try list(emptyList)))
        service.answerOpenTopic(.failure(.transport(.offline)))
        let home = HomeStore(service: service, memberGroupIDs: noGroups)

        await home.load()
        #expect(home.state == .failed(.transport(.offline)))

        let opened = try Fixture.personalTopicOpened.decode(OpenedTopic.self).conversation
        service.answerOpenTopic(.success(opened))
        await home.load()
        #expect(home.state == .loaded(.thread(ThreadAddress(opened))))
    }

    @Test("following a rotation reads home again and returns the new conversation's thread")
    func followRotation() async throws {
        let service = try service()
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
        await home.load()

        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        let personal = try #require(threads.conversations.first { $0.personal })
        service.queueLists(.success(threads))
        let address = await home.follow(rotationTo: personal.id)

        #expect(address == ThreadAddress(personal))
        #expect(home.state == .loaded(.threads(threads.conversations)))
    }

    @Test("a rotation the list does not hold yet, or a failed read, opens nothing and keeps home")
    func followRotationMissing() async throws {
        let service = try service()
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
        await home.load()
        let shown = home.state

        #expect(await home.follow(rotationTo: "not-listed") == nil)
        #expect(home.state == shown)

        service.queueLists(.failure(.transport(.timedOut)))
        #expect(await home.follow(rotationTo: "not-listed") == nil)
        #expect(home.state == shown)
        #expect(home.refreshError == .transport(.timedOut))
    }

    @Test("a refresh begun before a rotation does not replace the home the rotation read")
    func staleRefreshAfterRotation() async throws {
        let service = try service()
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
        await home.load()
        let shown = home.state

        let opener = service.holdNextList()
        let refreshing = Task { await home.refresh() }
        #expect(await settle { service.calls.count == 2 })

        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        let personal = try #require(threads.conversations.first { $0.personal })
        service.queueLists(.success(threads))
        #expect(await home.follow(rotationTo: personal.id) == ThreadAddress(personal))
        opener.finish()
        await refreshing.value

        // The held refresh answered the list from before the move, which home showed already.
        #expect(service.calls.count == 3)
        #expect(home.state != shown)
        #expect(home.state == .loaded(.threads(threads.conversations)))
    }

    @Test("a refresh its caller gave up on still lands its answer, is no failure, and is not doubled")
    func cancelledCaller() async throws {
        let service = try service()
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
        await home.load()

        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        service.queueLists(.success(threads))
        let opener = service.holdNextList()
        let refreshing = Task { await home.refresh() }
        #expect(await settle { service.calls.count == 2 })
        // The list's task is cancelled as it comes back on screen, and the new one asks again.
        refreshing.cancel()
        let again = Task { await home.refresh() }
        opener.finish()
        await refreshing.value
        await again.value

        #expect(service.calls.count == 2)
        #expect(home.state == .loaded(.threads(threads.conversations)))
        #expect(home.refreshError == nil)
    }

    @Test("a failed first read is shown, and loading again recovers")
    func failedFirstRead() async throws {
        let service = try service()
        service.queueLists(.failure(.transport(.offline)))
        let home = HomeStore(service: service, memberGroupIDs: noGroups)

        await home.load()
        #expect(home.state == .failed(.transport(.offline)))

        await home.load()
        let rooms = try Fixture.roomsList.decode(ConversationList.self)
        #expect(home.state == .loaded(try #require(ThreadHome.layout(list: rooms))))
    }

    @Test("a failed refresh keeps the home shown and says why")
    func failedRefresh() async throws {
        let service = try service()
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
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
        let home = HomeStore(service: service, memberGroupIDs: noGroups)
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
        let home = HomeStore(service: service, memberGroupIDs: noGroups)

        await home.refresh()

        #expect(home.state == .idle)
        #expect(service.calls.isEmpty)
    }
}
