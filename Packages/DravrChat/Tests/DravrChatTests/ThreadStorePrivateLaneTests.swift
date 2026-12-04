// ABOUTME: A coach's room of one athlete: the work thread read beside the room, and a private turn sent to it.
// ABOUTME: The lane's rows are drawn as private, a private send opens the work thread when none exists, a room send stays.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@MainActor
@Suite("A coach's private lane in a room of one athlete")
struct ThreadStorePrivateLaneTests {
    private static let athlete = "9d507147-ac03-43b0-a772-96f07e3e5ace"
    private static let workThread = "4a1da490-9137-4656-b0cc-4b5efa60fbfa"

    private func lane(workConversationID: String?) -> PrivateLane {
        PrivateLane(
            athleteUserID: Self.athlete, athleteName: "Adam Thibault", groupID: capturedGroupID,
            workConversationID: workConversationID)
    }

    private func store(
        _ service: ScriptedChatService, lane: PrivateLane?, clock: ManualClock = ManualClock()
    ) -> ThreadStore {
        ThreadStore(
            conversationID: capturedConversationID, groupID: capturedGroupID, privateLane: lane, service: service,
            policy: LiveUpdatePolicy(clock: clock))
    }

    private func roomService() throws -> ScriptedChatService {
        ScriptedChatService(
            page: try Fixture.coachRoomMessages.decode(MessagePage.self),
            transcript: try Fixture.coachTranscript.decode(RoomTranscript.self))
    }

    @Test("the work thread is read as a peek beside the room, and its rows are drawn as private")
    func readsTheLane() async throws {
        let service = try roomService()
        let work = try capturedPage(rows: 2)
        service.answerMessages(of: Self.workThread, with: work)
        let store = store(service, lane: lane(workConversationID: Self.workThread))

        await store.load()

        #expect(service.readTargets == [capturedConversationID, Self.workThread])
        #expect(service.calls.contains(.messages(window: ThreadStore.laneWindow)))
        let privateIDs = store.rows.filter { $0.audience == .privateLane }.map(\.id)
        #expect(privateIDs == work.messages.filter(\.role.isDisplayed).map(\.id))
        #expect(store.rows.contains { $0.audience == .room })
    }

    @Test("a private send with no work thread opens it, is sent there, and its rows join the lane")
    func privateSendOpensTheWorkThread() async throws {
        let service = try roomService()
        let store = store(service, lane: lane(workConversationID: nil))
        await store.load()
        let roomRows = store.rows.map(\.id)
        store.audience = .privateLane

        let feed = service.nextTurn()
        let sending = Task { await store.send("Lighten Thursday?") }
        await settle { store.reply != nil || store.failedTurn != nil }
        #expect(store.turnAudience == .privateLane)
        #expect(store.rows.last?.audience == .privateLane)
        for event in try await capturedEvents(.sendStream) {
            feed.yield(event)
        }
        feed.finish()
        await sending.value

        #expect(service.calls.contains(.athleteThread(athleteUserID: Self.athlete, groupID: capturedGroupID)))
        #expect(service.sendTargets == [Self.workThread])
        #expect(store.laneConversationID == Self.workThread)
        let added = store.rows.filter { !roomRows.contains($0.id) }
        #expect(!added.isEmpty)
        #expect(added.allSatisfy { $0.audience == .privateLane })
        #expect(store.failedTurn == nil)
    }

    @Test("a room send in a room with a lane reaches the room's own conversation")
    func roomSendStaysInTheRoom() async throws {
        let service = try roomService()
        let store = store(service, lane: lane(workConversationID: Self.workThread))
        await store.load()

        let feed = service.nextTurn()
        let sending = Task { await store.send("See you Thursday") }
        await settle { store.reply != nil || store.failedTurn != nil }
        feed.finish()
        await sending.value

        #expect(service.sendTargets == [capturedConversationID])
        #expect(!service.calls.contains { if case .athleteThread = $0 { true } else { false } })
    }

    @Test("a thread with no lane sends to its own conversation whatever the audience says")
    func noLaneIgnoresAudience() async throws {
        let service = try roomService()
        let store = store(service, lane: nil)
        await store.load()
        store.audience = .privateLane

        let feed = service.nextTurn()
        let sending = Task { await store.send("Hello") }
        await settle { store.reply != nil || store.failedTurn != nil }
        feed.finish()
        await sending.value

        #expect(service.sendTargets == [capturedConversationID])
        #expect(store.rows.allSatisfy { $0.audience == .room })
    }

    @Test("a work thread that cannot be opened fails the private turn before it is sent, and offers it again")
    func unopenedWorkThread() async throws {
        let service = try roomService()
        let refusal = APIError.server(
            ServerError(status: 503, code: ServerErrorCode(rawValue: "ResourceUnavailable"), message: "busy"))
        service.answerAthleteThread(.failure(refusal))
        let store = store(service, lane: lane(workConversationID: nil))
        await store.load()
        store.audience = .privateLane

        await store.send("Lighten Thursday?")

        #expect(service.sendTargets.isEmpty)
        #expect(store.failedTurn?.question.content == "Lighten Thursday?")
        #expect(store.rows.contains { $0.audience == .privateLane && $0.message.content == "Lighten Thursday?" })
    }

    @Test("the read marker names the room conversation's own newest row, never a newer row of the lane")
    func markReadSkipsTheLane() async throws {
        let service = try roomService()
        let note = ChatMessage(id: "lane-newest", role: .assistant, content: "Private note", createdAt: .distantFuture)
        service.answerMessages(
            of: Self.workThread, with: MessagePage(messages: [note], feedback: [], hasMore: false, awaitingReply: nil))
        let store = store(service, lane: lane(workConversationID: Self.workThread))
        await store.load()
        #expect(store.rows.last?.id == note.id)

        await store.markRead()

        let own = try #require(store.rows.last { $0.room == nil && $0.audience == .room })
        #expect(service.calls.last == .markRead(upTo: .message(own.id)))
        #expect(RoomThread.readMarkerRowID(in: store.rows) == own.id)
        #expect(store.refreshError == nil)
    }

    @Test("stopping a private turn stops it in the work thread")
    func stopsTheWorkThread() async throws {
        let service = try roomService()
        service.answerMessages(of: Self.workThread, with: try emptyPage())
        let store = store(service, lane: lane(workConversationID: Self.workThread))
        await store.load()
        store.audience = .privateLane

        let feed = service.nextTurn()
        let sending = Task { await store.send("Lighten Thursday?") }
        await settle { store.reply != nil }
        await store.stop()
        feed.finish()
        await sending.value

        #expect(service.stopTargets == [Self.workThread])
    }

    @Test("a lane the server fails to read leaves the room loaded, says so in the lane, and a refresh reads it")
    func laneFailureStaysInTheLane() async throws {
        let service = try roomService()
        let unavailable = APIError.unexpectedStatus(status: 503, requestID: nil, retryAfter: nil)
        let work = try capturedPage(rows: 2)
        service.answerMessages(of: Self.workThread, with: .failure(unavailable), .success(work))
        let store = store(service, lane: lane(workConversationID: Self.workThread))

        await store.load()

        #expect(store.loadState == .loaded)
        #expect(store.refreshError == nil)
        #expect(store.laneError == unavailable)
        #expect(!store.rows.isEmpty)
        #expect(store.rows.allSatisfy { $0.audience == .room })

        await store.refresh()

        #expect(store.laneError == nil)
        #expect(store.refreshError == nil)
        #expect(store.rows.contains { $0.audience == .privateLane })
    }

    @Test("a private turn whose stream drops is awaited in the lane, polled, and its answer lands there")
    func droppedPrivateTurnIsAwaited() async throws {
        let service = try roomService()
        let question = try capturedPage(rows: 1).messages[0]
        let awaiting = AwaitingReply(questionID: question.id, askedAt: question.createdAt)
        service.answerMessages(
            of: Self.workThread, with: .success(try emptyPage()),
            .success(try capturedPage(rows: 1, awaiting: awaiting)), .success(try capturedPage(rows: 2)))
        let clock = ManualClock()
        let store = store(service, lane: lane(workConversationID: Self.workThread), clock: clock)
        await store.load()
        store.audience = .privateLane

        let feed = service.nextTurn()
        let sending = Task { await store.send("Lighten Thursday?") }
        await settle { store.reply != nil }
        feed.finish()
        await sending.value

        #expect(store.awaitingSince == question.createdAt)
        #expect(store.turnAudience == .privateLane)
        #expect(await settle { clock.sleeperCount == 1 })
        clock.advance(by: .seconds(4))

        #expect(await settle { store.awaitingSince == nil })
        #expect(store.failedTurn == nil)
        let answered = try capturedPage(rows: 2).messages.filter(\.role.isDisplayed).map(\.id)
        let laneIDs = store.rows.filter { $0.audience == .privateLane }.map(\.id)
        #expect(laneIDs == answered)
        #expect(await settle { clock.sleeperCount == 0 })
    }
}
