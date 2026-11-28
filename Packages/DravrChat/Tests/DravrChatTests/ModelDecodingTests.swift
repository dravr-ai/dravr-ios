// ABOUTME: Decodes every conversation, message, transcript and envelope capture into the thread models.
// ABOUTME: Pins the field names, the optional members and the timestamp spellings the live server sends.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Testing

@Suite("The thread models read the live server's bodies")
struct ModelDecodingTests {
    @Test("a member's conversation list names its one room")
    func roomsList() throws {
        let list = try Fixture.roomsList.decode(ConversationList.self)

        #expect(list.total == 1)
        let room = try #require(list.rooms.first)
        #expect(room.id == "f16b34c5-5d28-42b2-8049-5052c6e39d63")
        #expect(room.kind == .room(groupID: "107fc634-465d-5a99-9057-5b92eecaff38"))
        #expect(room.groupName == "TrainingPeaks Squad")
        #expect(room.agentHandle == nil)
        #expect(room.lastMessage == nil)
        #expect(room.soloAthlete == nil)
        #expect(room.unreadCount == 0)
        try #expect(room.updatedAt == instant("2026-11-28T08:55:21.341952+00:00"))
    }

    @Test("a coach's list holds a room, a subject thread and the personal thread, each read as its kind")
    func coachList() throws {
        let list = try Fixture.coachRoomsList.decode(ConversationList.self)

        #expect(list.total == 3)
        #expect(
            list.conversations.map(\.kind) == [
                .room(groupID: "e7eafbe0-daf2-5cda-bc43-55e8fd75afeb"),
                .subject(athleteUserID: "9d507147-ac03-43b0-a772-96f07e3e5ace"),
                .direct,
            ])
        #expect(list.rooms.map(\.id) == ["de19f551-e5a0-4ad2-8786-83ed4beeaafd"])
        let personal = list.conversations[2]
        #expect(personal.personal)
        let last = try #require(personal.lastMessage)
        #expect(last.role == .assistant)
        #expect(last.preview.hasPrefix("Available commands:"))
        try #expect(last.createdAt == instant("2026-11-28T09:55:49.684204+00:00"))
    }

    @Test(
        "the opened, the held and the read conversation decode alike",
        arguments: [Fixture.conversation, .groupRoomHeld, .groupRoomOpened])
    func conversation(_ fixture: Fixture) throws {
        let conversation = try fixture.decode(Conversation.self)

        #expect(conversation.groupID != nil)
        #expect(!conversation.personal)
        #expect(conversation.subjectUserID == nil)
    }

    @Test("a room opened for a member is unbound: the group's agent answers")
    func openedRoomIsUnbound() throws {
        let conversation = try Fixture.groupRoomOpened.decode(Conversation.self)

        #expect(conversation.agentID == nil)
        #expect(conversation.groupID == "b4b0d3a0-5b2e-5dcc-a4d6-f30b137c5e89")
        #expect(conversation.title == "Tri — longue distance")
    }

    @Test("an empty conversation has no row, no more and nothing awaited")
    func emptyMessages() throws {
        let page = try Fixture.messagesEmpty.decode(MessagePage.self)

        #expect(page.messages.isEmpty)
        #expect(page.feedback.isEmpty)
        #expect(!page.hasMore)
        #expect(page.awaitingReply == nil)
    }

    @Test("a thread's rows keep their divider, their failed-turn notice and their stored controls")
    func messagesAfterSend() throws {
        let page = try Fixture.messagesAfterSend.decode(MessagePage.self)

        #expect(page.messages.count == 15)
        let interrupted = page.messages[1]
        #expect(interrupted.role == .assistant)
        #expect(interrupted.finishReason == FinishReason.interrupted)
        #expect(interrupted.channelType == nil)
        let reply = page.messages[3]
        #expect(reply.tokenCount == 81)
        #expect(reply.turnAttemptedWrite == false)
        let divider = page.messages[4]
        #expect(divider.role == .system)
        #expect(divider.content.isEmpty)
        #expect(divider.finishReason == FinishReason.divider)
        let help = page.messages[8]
        #expect(help.finishReason == FinishReason.command)
        let actions = try #require(help.actions)
        #expect(actions.title == "Available commands:")
        #expect(actions.actions.map(\.actionType) == Array(repeating: MessageAction.postback, count: 3))
        let status = page.messages[12]
        #expect(status.actions?.title == nil)
        #expect(status.actions?.actions.first?.value == "nx:0:about_me_more")
        #expect(page.messages.allSatisfy { $0.role.isDisplayed })
    }

    @Test("a room's transcript names its roster and attributes each entry to the member it concerns")
    func transcript() throws {
        let transcript = try Fixture.coachTranscript.decode(RoomTranscript.self)

        #expect(transcript.groupID == "e7eafbe0-daf2-5cda-bc43-55e8fd75afeb")
        #expect(transcript.members.count == 15)
        #expect(transcript.members.first?.role == "member")
        #expect(transcript.entries.map(\.speaker) == [.agent, .agent, .member, .agent])
        let reply = transcript.entries[0]
        #expect(!reply.own)
        #expect(!reply.withheld)
        #expect(reply.authorDisplayName == "Félix Morin")
        #expect(reply.messageID == "b7665d96-b42d-4cd5-ba4c-073c936df8d5")
        #expect(reply.corrects == nil)
        #expect(reply.corrector == nil)
        #expect(transcript.entries[2].own)
    }

    @Test("a room no one has spoken in has a roster and no entry")
    func emptyTranscript() throws {
        let transcript = try Fixture.emptyTranscript.decode(RoomTranscript.self)

        #expect(transcript.entries.isEmpty)
        #expect(transcript.members.map(\.displayName) == ["Bob Smith", "Mobile Test User"])
        #expect(transcript.members.allSatisfy { !$0.peerSharingConsent })
    }

    @Test("a slash command's single document is a whole turn: question, reply, blocks and telemetry")
    func envelope() throws {
        let turn = try Fixture.sendJSON.decode(TurnEnvelope.self)

        #expect(turn.turnID == "a281e7bc-2503-429c-b299-22fb0aa73350")
        #expect(turn.userMessage.content == "/status")
        #expect(turn.userMessage.finishReason == FinishReason.command)
        #expect(turn.assistant.finishReason == FinishReason.command)
        #expect(turn.assistant.blocks.count == 2)
        guard case .prose(let text) = turn.assistant.blocks[0] else {
            Issue.record("the first block is not prose")
            return
        }
        #expect(text.hasPrefix("Your Dravr status:"))
        guard case .actions(let actions) = turn.assistant.blocks[1] else {
            Issue.record("the second block is not a set of controls")
            return
        }
        #expect(actions.title == nil)
        #expect(actions.actions.first?.label == "Finish my profile")
        #expect(turn.rotatedToConversationID == nil)
        #expect(turn.welcomeMessage == nil)
        #expect(turn.telemetry.providerName == "platform")
        #expect(turn.telemetry.providerWarnings == nil)
        try #expect(turn.conversationUpdatedAt == instant("2026-11-28T09:55:32.976845+00:00"))
    }

    @Test("a block of a type this build does not know decodes as unsupported, and draws nothing")
    func unknownBlock() throws {
        let data = Data(#"{"type":"hologram","depth":3}"#.utf8)
        let block = try WireCoding.makeDecoder().decode(ReplyBlock.self, from: data)

        #expect(block == .unsupported(type: "hologram"))
    }
}
