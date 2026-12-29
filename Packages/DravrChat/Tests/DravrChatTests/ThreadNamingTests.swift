// ABOUTME: Tests how a thread names itself and its agent: the header's line, the agent as the product or by its title.
// ABOUTME: Also what a reply reveals of the specialist behind it, and who a list row names before its last words.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

/// A thread's address, a one-to-one thread unless `groupID` makes it a room.
private func address(
    title: String = "Ultra-Trail Agent", groupID: String? = nil, agentTitle: String? = "Ultra-Trail Agent",
    isPersonal: Bool
) -> ThreadAddress {
    ThreadAddress(
        conversationID: "c", groupID: groupID, title: title, agentTitle: agentTitle, isPersonal: isPersonal,
        isOutsideApp: false)
}

/// A row of the conversation list, decoded from the wire's shape as the list route sends it.
private func summary(
    title: String, agentTitle: String?, groupID: String?, personal: Bool, lastRole: String?
) throws -> ConversationSummary {
    let last: Any =
        lastRole.map { role -> [String: Any] in
            ["preview": "Available commands.", "role": role, "created_at": "2026-11-28T09:55:54Z"]
        } ?? NSNull()
    let row: [String: Any?] = [
        "id": UUID().uuidString, "title": title, "model": "gemini-2.5-flash", "message_count": 2,
        "total_tokens": 0, "agent_id": nil, "agent_handle": nil, "agent_title": agentTitle, "group_id": groupID,
        "group_name": groupID == nil ? nil : title, "channel_type": "web", "archived_at": nil, "personal": personal,
        "subject_user_id": nil, "subject_group_id": nil, "subject_display_name": nil, "last_message": last,
        "unread_count": 0, "created_at": "2026-11-28T09:55:51Z", "updated_at": "2026-11-28T09:55:54Z",
    ]
    let data = try JSONSerialization.data(withJSONObject: row.mapValues { $0 ?? NSNull() })
    return try WireCoding.makeDecoder().decode(ConversationSummary.self, from: data)
}

@Suite("The agent speaks as the product in the reader's own thread")
struct AgentNamingTests {
    @Test("the reader's own thread names its agent with the product's name and no role tag")
    func ownThread() {
        let naming = AgentNaming(
            address: address(isPersonal: true), groupAgentTitle: nil, productName: "Dravr")
        #expect(naming.name == "Dravr")
        #expect(!naming.showsRole)
        #expect(naming.signature(answeredByTitle: "Recovery Agent") == "Dravr")
        #expect(naming.signature(answeredByTitle: nil) == "Dravr")
    }

    @Test("a room names its agent by its title, tagged, and signs a reply with the agent that answered it")
    func room() {
        let room = address(title: "Route — Gran Fondo", groupID: "g", agentTitle: nil, isPersonal: false)
        let naming = AgentNaming(address: room, groupAgentTitle: "Route — Gran Fondo Agent", productName: "Dravr")
        #expect(naming.name == "Route — Gran Fondo Agent")
        #expect(naming.showsRole)
        #expect(naming.signature(answeredByTitle: "Recovery Coach") == "Recovery Coach")
        #expect(naming.signature(answeredByTitle: nil) == "Route — Gran Fondo Agent")
        #expect(naming.signature(answeredByTitle: "") == "Route — Gran Fondo Agent")
    }

    @Test("a personal thread that is a room is a room: its agent keeps its title and its tag")
    func personalRoom() {
        let room = address(title: "Club", groupID: "g", agentTitle: nil, isPersonal: true)
        let naming = AgentNaming(address: room, groupAgentTitle: "Club Agent", productName: "Dravr")
        #expect(naming.name == "Club Agent")
        #expect(naming.showsRole)
    }

    @Test("a thread about someone else names its agent by its title, or the product's when the server names none")
    func otherThread() {
        let named = AgentNaming(address: address(isPersonal: false), groupAgentTitle: nil, productName: "Dravr")
        #expect(named.name == "Ultra-Trail Agent")
        #expect(named.showsRole)
        let unnamed = AgentNaming(
            address: address(agentTitle: nil, isPersonal: false), groupAgentTitle: nil, productName: "Dravr")
        #expect(unnamed.name == "Dravr")
        #expect(unnamed.showsRole)
    }

    @Test("a reply in the reader's own thread reveals the specialist its row names, and only that one")
    func specialist() {
        let own = AgentNaming(address: address(isPersonal: true), groupAgentTitle: nil, productName: "Dravr")
        #expect(own.specialist(answeredByTitle: "Recovery Agent") == "Recovery Agent")
        // A row no model turn wrote (a welcome, a command's answer) names no agent: the thread's
        // agent is not revealed in its place.
        #expect(own.specialist(answeredByTitle: nil) == nil)
        #expect(own.specialist(answeredByTitle: "") == nil)
        let room = AgentNaming(
            address: address(groupID: "g", isPersonal: false), groupAgentTitle: "Club Agent", productName: "Dravr")
        #expect(room.specialist(answeredByTitle: "Recovery Agent") == nil)
    }
}

@Suite("A thread's name in the list and its header")
struct ThreadNameTests {
    @Test("the reader's own thread goes by the product's name, whatever the server titles it")
    func ownThread() {
        for title in ["Ultra-Trail Agent", "New conversation 2026-11-28 09:55", ""] {
            #expect(address(title: title, isPersonal: true).name(productName: "Dravr") == "Dravr")
        }
    }

    @Test("any other thread goes by the server's title, empty when it holds none")
    func otherThreads() {
        #expect(
            address(title: "Route — Gran Fondo", groupID: "g", isPersonal: false).name(productName: "Dravr")
                == "Route — Gran Fondo")
        #expect(address(title: "Club", groupID: "g", isPersonal: true).name(productName: "Dravr") == "Club")
        #expect(address(title: "", isPersonal: false).name(productName: "Dravr").isEmpty)
    }
}

@Suite("A list row names who wrote its last words only where the row does not say it")
struct PreviewAuthorTests {
    @Test("the agent of a one-to-one thread is never named before its own words")
    func oneToOne() throws {
        let personal = try summary(
            title: "Ultra-Trail Agent", agentTitle: "Ultra-Trail Agent", groupID: nil, personal: true,
            lastRole: "assistant")
        #expect(PreviewAuthor(of: personal) == .unnamed)
        let other = try summary(
            title: "Morning check", agentTitle: "Ultra-Trail Agent", groupID: nil, personal: false,
            lastRole: "assistant")
        #expect(PreviewAuthor(of: other) == .unnamed)
    }

    @Test("a room names its bound agent before its words, and leaves an unbound room's reply unnamed")
    func room() throws {
        let bound = try summary(
            title: "Route — Gran Fondo", agentTitle: "Route — Gran Fondo Agent", groupID: "g", personal: false,
            lastRole: "assistant")
        #expect(PreviewAuthor(of: bound) == .agent(name: "Route — Gran Fondo Agent"))
        let unbound = try summary(
            title: "Club", agentTitle: nil, groupID: "g", personal: false, lastRole: "assistant")
        #expect(PreviewAuthor(of: unbound) == .unnamed)
    }

    @Test("the reader's own words are theirs in every thread, and a thread with none previews nothing")
    func reader() throws {
        for groupID in [nil, "g"] {
            let thread = try summary(
                title: "Club", agentTitle: "Club Agent", groupID: groupID, personal: groupID == nil, lastRole: "user")
            #expect(PreviewAuthor(of: thread) == .reader)
        }
        let empty = try summary(title: "Club", agentTitle: nil, groupID: "g", personal: false, lastRole: nil)
        #expect(PreviewAuthor(of: empty) == nil)
    }

    @Test("the recorded personal row previews the agent's words alone")
    func recordedPersonalRow() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self).conversations
        let personal = try #require(threads.first { $0.personal })
        #expect(PreviewAuthor(of: personal) == .unnamed)
    }
}

@Suite("A thread's header names its room or its agent")
struct ThreadSubtitleTests {
    private func address(title: String, groupID: String?, isPersonal: Bool = false) -> ThreadAddress {
        ThreadAddress(
            conversationID: "c", groupID: groupID, title: title, agentTitle: nil, isPersonal: isPersonal,
            isOutsideApp: false)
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
        let direct = address(title: "Spring half", groupID: nil)
        #expect(
            ThreadSubtitle(address: direct, agentName: "Dravr", memberCount: 0, coachName: "Marc")
                == .agent(name: "Dravr"))
    }

    @Test("the reader's own thread names the agent that leads it, whatever it is called and whoever coaches")
    func ownThreadNamesItsLead() {
        for title in ["Ultra-Trail Agent", "Dravr", "New conversation 2026-11-28 09:55"] {
            let own = address(title: title, groupID: nil, isPersonal: true)
            #expect(
                ThreadSubtitle(
                    address: own, agentName: "Dravr", memberCount: 3, coachName: "Marc", leadName: "Ultra-Trail Agent")
                    == .lead(name: "Ultra-Trail Agent"))
        }
    }

    @Test("a room and a coach's thread keep their line, whoever leads the reader's own thread")
    func othersIgnoreTheLead() {
        let room = address(title: "Club", groupID: "g", isPersonal: true)
        #expect(
            ThreadSubtitle(address: room, agentName: "Club Agent", memberCount: 6, leadName: "Ultra-Trail Agent")
                == .members(count: 6))
        let coachThread = address(title: "Spring half", groupID: nil)
        #expect(
            ThreadSubtitle(address: coachThread, agentName: "Dravr", memberCount: 0, leadName: "Ultra-Trail Agent")
                == .agent(name: "Dravr"))
    }

    @Test("the reader's own thread has no line under its title while no agent is known to lead it")
    func ownThreadWithoutALead() {
        for title in ["Ultra-Trail Agent", "Dravr", "New conversation 2026-11-28 09:55"] {
            let own = address(title: title, groupID: nil, isPersonal: true)
            #expect(ThreadSubtitle(address: own, agentName: "Dravr", memberCount: 0) == nil)
            #expect(
                ThreadSubtitle(address: own, agentName: "Dravr", memberCount: 3, coachName: "Marc", leadName: "") == nil
            )
        }
    }

    @Test("a personal thread that is a room still names its room's voices")
    func personalRoom() {
        let room = address(title: "TrainingPeaks Squad", groupID: "g", isPersonal: true)
        #expect(
            ThreadSubtitle(address: room, agentName: "Dravr", memberCount: 2, coachName: "Marc")
                == .coachAndAgent(coach: "Marc", agent: "Dravr"))
    }

    @Test("a thread titled with its agent's name says only that it is an agent, never the name twice")
    func titleIsTheAgent() {
        let direct = address(title: "Ultra-Trail Agent", groupID: nil)
        #expect(ThreadSubtitle(address: direct, agentName: "Ultra-Trail Agent", memberCount: 0) == .agentRole)
        #expect(ThreadSubtitle(address: direct, agentName: " ultra-trail agent", memberCount: 0) == .agentRole)
    }

    @Test("a thread whose title is not its agent's name names the agent")
    func namedAgent() {
        let topic = address(title: "Spring half", groupID: nil)
        #expect(
            ThreadSubtitle(address: topic, agentName: "Ultra-Trail Agent", memberCount: 0)
                == .agent(name: "Ultra-Trail Agent"))
    }
}
