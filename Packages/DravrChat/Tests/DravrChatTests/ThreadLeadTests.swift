// ABOUTME: Tests who leads the reader's own thread: known on opening, read again once a turn ends, kept when a read fails.
// ABOUTME: Only the reader's own thread has a lead, and nothing is read until its header shows.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@MainActor
@Suite("Who leads the reader's own thread")
struct ThreadLeadTests {
    private static let trail = "Ultra-Trail Agent"
    private static let road = "Road Running Agent"

    /// The answer of a server on which `title` leads the captured thread.
    private func led(by title: String?) throws -> Result<PersonalThread?, APIError> {
        let conversation = try #require(try HomeLayoutTests.personal())
        #expect(conversation.id == capturedConversationID)
        return .success(PersonalThread(conversation: conversation, agentTitle: title))
    }

    /// The reader's own thread, loaded with its header on screen, led by ``trail``.
    private func shownThread(page: MessagePage? = nil) async throws -> StoreHarness {
        let harness = StoreHarness(page: try page ?? emptyPage(), leadTitle: Self.trail)
        harness.service.answerPersonal(try led(by: Self.trail))
        await harness.store.load()
        await harness.store.lead?.show()
        #expect(harness.store.lead?.name == Self.trail)
        #expect(harness.personalReads == 1)
        return harness
    }

    /// The thread while the server writes the reply to its one question.
    private func awaitingPage() throws -> MessagePage {
        let question = try capturedPage(rows: 1).messages[0]
        return try capturedPage(
            rows: 1, awaiting: AwaitingReply(questionID: question.id, askedAt: question.createdAt))
    }

    /// Sends a message whose turn is the captured one, and waits until it has ended.
    private func takeATurn(in harness: StoreHarness) async throws {
        let turn = harness.service.nextTurn()
        let sending = await harness.beginSending("/agent add @road-running")
        for event in try await capturedEvents(.slashStatusStream) {
            turn.yield(event)
        }
        turn.finish()
        await sending.value
        #expect(harness.store.reply == nil)
        #expect(harness.store.failedTurn == nil)
    }

    @Test("only the reader's own thread has a lead")
    func ownThreadOnly() throws {
        let service = ScriptedChatService(page: try emptyPage())
        for (groupID, isPersonal) in [("g", true), ("g", false), (nil, false)] as [(String?, Bool)] {
            let address = ThreadAddress(
                conversationID: "c", groupID: groupID, title: "Club", agentTitle: Self.trail, isPersonal: isPersonal,
                isOutsideApp: false)
            #expect(ThreadLead(address: address, service: service) == nil)
        }
    }

    @Test("the name the address carries shows at once, and showing the header reads the server's")
    func readOnShowing() async throws {
        let harness = StoreHarness(page: try emptyPage(), leadTitle: Self.trail)
        harness.service.answerPersonal(try led(by: Self.road))
        #expect(harness.store.lead?.name == Self.trail)

        await harness.store.lead?.show()

        #expect(harness.store.lead?.name == Self.road)
    }

    @Test("a turn that ends reads the lead once, so a switch shows")
    func followsASwitch() async throws {
        let harness = try await shownThread()
        harness.service.answerPersonal(try led(by: Self.road))

        try await takeATurn(in: harness)

        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 2)
    }

    @Test("a read that fails after a turn keeps the last name, and the next turn reads again")
    func failedReadKeepsTheName() async throws {
        let harness = try await shownThread()
        harness.service.answerPersonal(.failure(.transport(.offline)), try led(by: Self.road))

        try await takeATurn(in: harness)
        #expect(harness.store.lead?.name == Self.trail)
        #expect(harness.store.refreshError == nil, "the header's own read is not the thread's failure")

        try await takeATurn(in: harness)
        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 3)
    }

    @Test("a server that names no agent leaves no name")
    func noAgentNamed() async throws {
        let harness = try await shownThread()
        harness.service.answerPersonal(try led(by: nil))

        try await takeATurn(in: harness)

        #expect(harness.store.lead?.name == nil)
    }

    @Test("an answer about another thread, or about none, keeps the name")
    func otherThread() async throws {
        let harness = try await shownThread()
        let other = try Fixture.personalTopicOpened.decode(OpenedTopic.self).conversation
        harness.service.answerPersonal(
            .success(PersonalThread(conversation: other, agentTitle: Self.road)), .success(nil))

        try await takeATurn(in: harness)
        try await takeATurn(in: harness)

        #expect(harness.store.lead?.name == Self.trail)
        #expect(harness.personalReads == 3)
    }

    @Test("a turn whose stream failed reads the lead too: the server may have run it")
    func failedTurnReads() async throws {
        let harness = try await shownThread()
        harness.service.answerPersonal(try led(by: Self.road))
        let turn = harness.service.nextTurn()

        let sending = await harness.beginSending("/agent add @road-running")
        turn.finish()
        await sending.value

        #expect(harness.store.failedTurn != nil)
        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 2)
    }

    @Test("a reply the server finished with no stream here reads the lead when it lands, not while it is awaited")
    func awaitedTurnReads() async throws {
        let harness = try await shownThread(page: try awaitingPage())
        #expect(harness.store.awaitingSince != nil)
        harness.service.answerPersonal(try led(by: Self.road))

        await harness.store.refresh()
        #expect(harness.personalReads == 1)

        harness.service.queue(.success(try capturedPage(rows: 2)))
        await harness.store.refresh()
        #expect(harness.store.awaitingSince == nil)
        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 2)
    }

    @Test("a failed turn a later read finds answered reads the lead then, when nothing was reachable as it failed")
    func turnSettledLateReads() async throws {
        let harness = try await shownThread()
        harness.service.queue(.failure(.transport(.offline)), .success(try capturedPage(rows: 2)))
        harness.service.answerPersonal(.failure(.transport(.offline)), try led(by: Self.road))
        let turn = harness.service.nextTurn()
        let sending = await harness.beginSending("/agent add @road-running")
        turn.finish()
        await sending.value
        #expect(harness.store.failedTurn != nil)
        #expect(harness.store.lead?.name == Self.trail)
        #expect(harness.personalReads == 2)

        await harness.store.refresh()

        #expect(harness.store.failedTurn == nil)
        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 3)
    }

    @Test("a send that fails while an earlier reply was awaited reads the lead once")
    func failureOverAnAwaitedTurnReadsOnce() async throws {
        let harness = try await shownThread(page: try awaitingPage())
        harness.service.queue(.success(try capturedPage(rows: 2)))
        harness.service.refuseNextTurn(.transport(.offline))

        await harness.store.send("How was my week?")

        #expect(harness.store.failedTurn != nil)
        #expect(harness.store.awaitingSince == nil)
        #expect(harness.personalReads == 2)
    }

    @Test("a return to the app that finds the awaited reply reads the lead once")
    func returnToAnAnsweredTurnReadsOnce() async throws {
        let harness = try await shownThread(page: try awaitingPage())
        await harness.store.setForeground(false)
        harness.service.queue(.success(try capturedPage(rows: 2)))
        harness.service.answerPersonal(try led(by: Self.road))

        await harness.store.setForeground(true)

        #expect(harness.store.awaitingSince == nil)
        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 2)
    }

    @Test("a return to the app reads the lead once; a read of the thread alone does not")
    func returnReads() async throws {
        let harness = try await shownThread()
        await harness.store.refresh()
        #expect(harness.personalReads == 1)
        harness.service.answerPersonal(try led(by: Self.road))

        await harness.store.setForeground(false)
        await harness.store.setForeground(true)

        #expect(harness.store.lead?.name == Self.road)
        #expect(harness.personalReads == 2)
    }

    @Test("a read that began before a switch does not bring the earlier name back")
    func overtakenRead() async throws {
        let harness = try await shownThread()
        let lead = try #require(harness.store.lead)
        harness.service.answerPersonal(try led(by: Self.trail), try led(by: Self.road))
        let gate = harness.service.holdNextPersonal()
        let overtaken = Task { await lead.refresh() }
        await settle { harness.personalReads == 2 }

        await lead.refresh()
        #expect(lead.name == Self.road)
        gate.finish()
        await overtaken.value

        #expect(lead.name == Self.road)
    }

    @Test("a read that answers after a later one failed still names the lead")
    func laterReadFailed() async throws {
        let harness = try await shownThread()
        let lead = try #require(harness.store.lead)
        harness.service.answerPersonal(try led(by: Self.road), .failure(.transport(.offline)))
        let gate = harness.service.holdNextPersonal()
        let answered = Task { await lead.refresh() }
        await settle { harness.personalReads == 2 }

        await lead.refresh()
        #expect(lead.name == Self.trail)
        gate.finish()
        await answered.value

        #expect(lead.name == Self.road)
    }

    @Test("a thread whose header is not drawn reads no lead")
    func notShown() async throws {
        let harness = StoreHarness(page: try emptyPage(), leadTitle: Self.trail)
        await harness.store.load()

        try await takeATurn(in: harness)

        #expect(harness.personalReads == 0)
    }
}

extension StoreHarness {
    /// How many times the personal thread was read.
    fileprivate var personalReads: Int {
        service.calls.count { $0 == .personal }
    }
}
