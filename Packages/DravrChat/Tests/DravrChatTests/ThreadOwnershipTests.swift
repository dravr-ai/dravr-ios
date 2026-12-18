// ABOUTME: Tests which threads are the caller's own, where a reply's reconnect may connect the caller's account.
// ABOUTME: A group room and a coach's thread about an athlete are not: a reply there can be about someone else.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import Testing

@Suite("The caller's own thread")
struct ThreadOwnershipTests {
    private func address(groupID: String?, isPersonal: Bool) -> ThreadAddress {
        ThreadAddress(
            conversationID: "c1", groupID: groupID, title: "", agentTitle: nil, isPersonal: isPersonal,
            isOutsideApp: false)
    }

    @Test("the personal thread is the caller's own")
    func personal() {
        #expect(address(groupID: nil, isPersonal: true).isCallersOwn)
    }

    @Test("a group room is not, whoever's reply it shows")
    func room() {
        #expect(!address(groupID: "g1", isPersonal: false).isCallersOwn)
        #expect(!address(groupID: "g1", isPersonal: true).isCallersOwn)
    }

    @Test("a coach's thread about an athlete is not: its replies are about the athlete")
    func workThread() {
        #expect(!address(groupID: nil, isPersonal: false).isCallersOwn)
    }

    @Test("home's personal thread is the caller's own and each of its rooms is not")
    func home() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self)
        let layout = try #require(ThreadHome.layout(list: threads))
        let personal = try #require(threads.conversations.first { $0.personal })
        #expect(ThreadAddress(personal).isCallersOwn)
        #expect(!layout.rooms.isEmpty)
        #expect(layout.rooms.allSatisfy { !$0.isCallersOwn })
    }
}
