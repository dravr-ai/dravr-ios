// ABOUTME: Tests how a coach's own thread is found among their athletes' rooms, opened when they have none, and followed.
// ABOUTME: Finding it never creates it; a failed read keeps the thread shown, and a moved thread replaces it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@Suite("Personal thread")
@MainActor
struct PersonalThreadTests {
    private static let listCall = ScriptedChatService.Call.conversations(limit: ConversationList.largestPage)

    private func service() throws -> ScriptedChatService {
        ScriptedChatService(page: try Fixture.messagesEmpty.decode(MessagePage.self))
    }

    /// A list of rooms alone: a coach who opened their athletes' rooms and never their own thread.
    private func roomsOnly() throws -> ConversationList {
        let list = try Fixture.roomsList.decode(ConversationList.self)
        #expect(!list.conversations.isEmpty)
        #expect(list.conversations.allSatisfy { $0.groupID != nil && !$0.personal })
        return list
    }

    @Test("the thread is found among rooms, with its agent's title, and no other route is asked")
    func foundAmongRooms() async throws {
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let personal = try #require(list.conversations.first { $0.personal })
        #expect(list.conversations.contains { $0.groupID != nil })
        let service = try service()
        service.queueLists(.success(list))
        let store = PersonalThreadStore(service: service)

        await store.load()

        #expect(store.state == .loaded(ThreadAddress(personal)))
        #expect(service.calls == [Self.listCall])
    }

    @Test("a list of rooms alone asks the server which thread is the person's, never landing on a room")
    func resolvedByTheServer() async throws {
        let resolved = PersonalThread(
            conversation: try #require(try HomeLayoutTests.personal()), agentTitle: "Road Running Agent")
        let service = try service()
        service.queueLists(.success(try roomsOnly()))
        service.answerPersonal(.success(resolved))
        let store = PersonalThreadStore(service: service)

        await store.load()

        #expect(store.state == .loaded(ThreadAddress(resolved)))
        #expect(service.calls == [Self.listCall, .personal])
    }

    @Test("a person with no thread of their own is told apart, and only opening it creates one")
    func opensOnlyWhenShown() async throws {
        let service = try service()
        service.queueLists(.success(try roomsOnly()), .success(try roomsOnly()))
        let store = PersonalThreadStore(service: service)

        await store.load()
        #expect(store.state == .absent)
        #expect(!service.calls.contains(.openPersonalTopic))

        await store.open()
        let opened = try Fixture.personalTopicOpened.decode(OpenedTopic.self).conversation
        #expect(store.state == .loaded(ThreadAddress(opened)))
        #expect(service.calls == [Self.listCall, .personal, Self.listCall, .personal, .openPersonalTopic])

        await store.open()
        #expect(service.calls.count == 5, "a thread already open was opened again")
    }

    /// What a later look at a person who had no thread does.
    enum Look: CaseIterable {
        case load, refresh, open
    }

    @Test("a thread the server made since none was found is found, never started over", arguments: Look.allCases)
    func madeByTheServer(look: Look) async throws {
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let personal = try #require(list.conversations.first { $0.personal })
        let service = try service()
        service.queueLists(.success(try roomsOnly()), .success(list))
        let store = PersonalThreadStore(service: service)
        await store.load()
        #expect(store.state == .absent)

        switch look {
        case .load: await store.load()
        case .refresh: await store.refresh()
        case .open: await store.open()
        }

        #expect(store.state == .loaded(ThreadAddress(personal)))
        #expect(!service.calls.contains(.openPersonalTopic))
    }

    @Test("a refresh a moved turn overtook changes nothing, and the next one still reads")
    func refreshAfterAnOvertakenOne() async throws {
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let personal = try #require(list.conversations.first { $0.personal })
        let service = try service()
        service.queueLists(.success(list), .success(list), .success(list), .success(list))
        let store = PersonalThreadStore(service: service)
        await store.load()

        let gate = service.holdNextList()
        let overtaken = Task { await store.refresh() }
        while service.calls.count < 2 {
            await Task.yield()
        }
        _ = await store.follow(rotationTo: personal.id)
        gate.finish()
        await overtaken.value
        let reads = service.calls.count

        await store.refresh()

        #expect(service.calls.count == reads + 1, "no refresh reads once one was overtaken")
        #expect(store.state == .loaded(ThreadAddress(personal)))
    }

    @Test("two opens at once create one thread")
    func opensOnce() async throws {
        let service = try service()
        service.queueLists(.success(try roomsOnly()))
        let store = PersonalThreadStore(service: service)

        async let first: Void = store.open()
        async let second: Void = store.open()
        _ = await (first, second)

        #expect(service.calls.filter { $0 == .openPersonalTopic }.count == 1)
    }

    @Test("a first read that fails says why, and the next one reads again")
    func failsThenLoads() async throws {
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let service = try service()
        service.queueLists(.failure(.transport(.offline)), .success(list))
        let store = PersonalThreadStore(service: service)

        await store.load()
        #expect(store.state == .failed(.transport(.offline)))

        await store.load()
        guard case .loaded(let address) = store.state else {
            Issue.record("the thread was not read again: \(store.state)")
            return
        }
        #expect(address.isCallersOwn)
    }

    @Test("a refresh that fails keeps the thread shown")
    func refreshFailureKeepsTheThread() async throws {
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let service = try service()
        service.queueLists(.success(list), .failure(.transport(.offline)))
        let store = PersonalThreadStore(service: service)
        await store.load()
        let shown = store.state

        await store.refresh()

        #expect(store.state == shown)
        #expect(service.calls == [Self.listCall, Self.listCall])
    }

    @Test("a turn that moved the person to a fresh thread of their own brings that one, and opens nothing over it")
    func followsAReset() async throws {
        let resolved = PersonalThread(
            conversation: try #require(try HomeLayoutTests.personal()), agentTitle: "Road Running Agent")
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let moved = try #require(list.conversations.first { $0.personal })
        let service = try service()
        service.queueLists(.success(try roomsOnly()), .success(list))
        service.answerPersonal(.success(resolved))
        let store = PersonalThreadStore(service: service)
        await store.load()

        let over = await store.follow(rotationTo: moved.id)

        #expect(over == nil)
        #expect(store.state == .loaded(ThreadAddress(moved)))
    }

    @Test("a turn that created a group opens that group's thread over the person's own")
    func followsAGroup() async throws {
        let list = try Fixture.roomsListAfterSend.decode(ConversationList.self)
        let room = try #require(list.conversations.first { $0.groupID != nil })
        let service = try service()
        service.queueLists(.success(list), .success(list))
        let store = PersonalThreadStore(service: service)
        await store.load()
        let own = store.state

        let over = await store.follow(rotationTo: room.id)

        #expect(over == ThreadAddress(room))
        #expect(store.state == own)
    }
}
