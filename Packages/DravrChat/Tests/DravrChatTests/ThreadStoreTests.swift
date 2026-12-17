// ABOUTME: An open thread's store: the first read, the optimistic send, a captured turn applied frame by frame.
// ABOUTME: Covers a personal thread and a group room, where the turn's own rows take over the room's copies of them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@MainActor
@Suite("An open thread reads, sends and applies its turn")
struct ThreadStoreTests {
    @Test("the first read of a thread with no rows shows nothing and reads the newest window once")
    func firstRead() async throws {
        let harness = StoreHarness(page: try emptyPage())

        await harness.store.load()
        await harness.store.load()

        #expect(harness.store.loadState == .loaded)
        #expect(harness.store.rows.isEmpty)
        #expect(harness.service.calls == [.messages(window: .newest)])
    }

    @Test("a thread nobody is looking at is read as a peek, which leaves it unread, and read in full once they are")
    func unwatchedRead() async throws {
        let harness = StoreHarness(page: try emptyPage())

        await harness.store.setForeground(false)
        await harness.store.load()
        await harness.store.refresh()
        #expect(harness.store.loadState == .loaded)
        let peek = ScriptedChatService.Call.messages(window: MessageWindow(peek: true))
        #expect(harness.service.calls == [peek, peek])

        await harness.store.setForeground(true)
        #expect(harness.service.calls == [peek, peek, .messages(window: .newest)])
    }

    @Test("a room's first read weaves the room's entries through the caller's own rows")
    func roomRead() async throws {
        let harness = StoreHarness(
            page: try Fixture.coachRoomMessages.decode(MessagePage.self), groupID: capturedGroupID,
            transcript: try Fixture.coachTranscript.decode(RoomTranscript.self))

        await harness.store.load()

        #expect(
            harness.store.rows.map(\.id) == [
                "room-53b2bcbf-0d23-43a0-9ca2-4a7b54a5d8be", "room-a051b932-5723-4a7c-bbfc-f7af6d0ed8ec",
                "685975c6-1154-4467-b32a-403450b00539", "b92e06c8-cbf7-48fa-8679-165865dc3ed0",
            ])
        #expect(harness.store.members.count == 15)
        #expect(
            harness.service.calls == [.messages(window: .newest), .transcript(groupID: capturedGroupID, before: nil)])
    }

    @Test("a failed first read shows the failure, and a second load reads again")
    func failedFirstRead() async throws {
        let harness = StoreHarness(page: try emptyPage())
        harness.service.queue(.failure(.transport(.offline)))

        await harness.store.load()
        #expect(harness.store.loadState == .failed(.transport(.offline)))

        await harness.store.load()
        #expect(harness.store.loadState == .loaded)
    }

    @Test("a message sent while the first read is in flight is not sent, and the read still lands")
    func sendDuringFirstRead() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        let opener = harness.service.holdNextRead()
        let loading = Task { await store.load() }
        await settle { harness.service.messageReads == 1 }
        #expect(store.loadState == .loading)

        let feed = harness.service.nextTurn()
        let sending = Task { await store.send("How was my last run? One sentence.") }
        for event in try await capturedEvents(.sendStream) {
            feed.yield(event)
        }
        feed.finish()
        await sending.value
        opener.finish()
        await loading.value

        #expect(!harness.service.calls.contains { if case .send = $0 { true } else { false } })
        #expect(store.loadState == .loaded)
        await store.refresh()
        #expect(harness.service.messageReads == 2)
    }

    @Test("a message shows at once, its progress and its block arrive live, and done puts the stored rows in place")
    func streamedTurn() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let events = try await capturedEvents(.sendStream)

        let sending = await harness.beginSending("How was my last run? One sentence.")
        let pending = try #require(store.rows.first)
        #expect(store.rows.count == 1)
        #expect(pending.id.hasPrefix(ThreadStore.pendingRowIDPrefix))
        #expect(pending.isLocal)
        #expect(pending.message.content == "How was my last run? One sentence.")
        #expect(store.reply?.hasStarted == false)

        for event in events.prefix(5) {
            feed.yield(event)
        }
        await settle { store.reply?.blocks.count == 1 }
        #expect(store.reply?.progress.map(\.id) == ["prompt_assembly", "dispatch"])
        #expect(store.reply?.progress.map(\.status) == ["finished", "finished"])
        #expect(store.reply?.text.isEmpty == true)
        #expect(store.reply?.hasStarted == true)

        feed.yield(events[5])
        await sending.value

        #expect(store.reply == nil)
        #expect(store.failedTurn == nil)
        #expect(store.rows.allSatisfy { !$0.isLocal })
        #expect(
            store.rows.map(\.id) == ["e8da63d0-f797-4b5e-99c4-7f54bac3ddfd", "85ef69e3-db41-424b-8fd0-10db3aa87e85"])
        #expect(store.replyBlocks["85ef69e3-db41-424b-8fd0-10db3aa87e85"]?.count == 1)
        #expect(
            harness.service.calls.last == .send(OutgoingMessage(content: "How was my last run? One sentence.")))
    }

    @Test("a reply has not started before any frame, and has once the server reports a stage, before any word")
    func startedOnStage() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("How was my last run? One sentence.")
        #expect(store.reply?.hasStarted == false)

        let stage = try #require(try await capturedEvents(.sendStream).first)
        guard case .progress = stage else {
            Issue.record("the capture does not open on a progress frame")
            return
        }
        feed.yield(stage)
        await settle { store.reply?.progress.isEmpty == false }
        #expect(store.reply?.text.isEmpty == true)
        #expect(store.reply?.blocks.isEmpty == true)
        #expect(store.reply?.hasStarted == true)

        feed.finish()
        await sending.value
    }

    @Test("earlier rows are read once at a time, go before the rows held, and say whether more remain")
    func earlierRows() async throws {
        let rows = try Fixture.messagesAfterSend.decode(MessagePage.self).messages
        try #require(rows.count >= 2)
        let harness = StoreHarness(
            page: MessagePage(messages: Array(rows.dropFirst()), feedback: [], hasMore: true, awaitingReply: nil))
        let store = harness.store
        await store.load()
        #expect(store.hasEarlier)
        #expect(!store.isLoadingEarlier)

        harness.service.queue(
            .success(MessagePage(messages: Array(rows.prefix(1)), feedback: [], hasMore: false, awaitingReply: nil)))
        let opener = harness.service.holdNextRead()
        let loading = Task { await store.loadEarlier() }
        await settle { store.isLoadingEarlier }
        #expect(store.isLoadingEarlier)
        await store.loadEarlier()
        opener.finish()
        await loading.value

        #expect(!store.isLoadingEarlier)
        #expect(!store.hasEarlier)
        #expect(store.rows.first?.id == rows.first?.id)
        let oldest = try #require(rows.dropFirst().first)
        #expect(harness.service.calls.filter { $0 == .messages(window: MessageWindow(before: oldest.id)) }.count == 1)
    }

    @Test("once a streamed reply lands, marking the thread read names the reply, never the pending row")
    func markReadAfterTurn() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("How was my last run? One sentence.")

        await store.markRead()
        #expect(!harness.service.calls.contains { if case .markRead = $0 { true } else { false } })

        for event in try await capturedEvents(.sendStream) {
            feed.yield(event)
        }
        await sending.value
        await store.markRead()

        #expect(harness.service.calls.last == .markRead(upTo: .message("85ef69e3-db41-424b-8fd0-10db3aa87e85")))
    }

    @Test("a room whose newest row is another member's marks the read up to that row's entry")
    func markReadNamesTheRoomEntry() async throws {
        let harness = StoreHarness(
            page: try emptyPage(), groupID: capturedGroupID,
            transcript: try Fixture.coachTranscript.decode(RoomTranscript.self))
        let store = harness.store
        await store.load()
        let newest = try #require(store.rows.last)
        let entryID = try #require(RoomThread.entryID(of: newest))

        await store.markRead()

        #expect(harness.service.calls.last == .markRead(upTo: .entry(entryID)))
        #expect(store.refreshError == nil)
    }

    @Test("streamed text appends, and a retraction empties the bubble before the reply")
    func textSlices() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("Plan Sunday?")

        feed.yield(.delta("Rest "))
        feed.yield(.delta("on Sunday."))
        await settle { store.reply?.text == "Rest on Sunday." }
        #expect(store.reply?.text == "Rest on Sunday.")
        feed.yield(.retract)
        await settle { store.reply?.text.isEmpty == true }
        #expect(store.reply?.text.isEmpty == true)
        feed.yield(.delta("Sunday off."))
        await settle { store.reply?.text == "Sunday off." }
        #expect(store.reply?.text == "Sunday off.")

        feed.finish()
        await sending.value
    }

    @Test("a turn into a room takes over the room's copies of its own question and reply")
    func roomTurn() async throws {
        let harness = StoreHarness(
            page: try emptyPage(), groupID: capturedGroupID,
            transcript: try Fixture.coachTranscript.decode(RoomTranscript.self))
        let store = harness.store
        await store.load()
        #expect(store.rows.count == 4)
        #expect(store.rows.allSatisfy { $0.room != nil })
        let feed = harness.service.nextTurn()

        let sending = await harness.beginSending("@dravr one line: what should the group focus on this week?")
        for event in try await capturedEvents(.groupSendStream) {
            feed.yield(event)
        }
        await sending.value

        #expect(
            store.rows.map(\.id) == [
                "room-53b2bcbf-0d23-43a0-9ca2-4a7b54a5d8be", "room-a051b932-5723-4a7c-bbfc-f7af6d0ed8ec",
                "685975c6-1154-4467-b32a-403450b00539", "b92e06c8-cbf7-48fa-8679-165865dc3ed0",
            ])
        #expect(RoomThread.readMarkerRowID(in: store.rows) == "b92e06c8-cbf7-48fa-8679-165865dc3ed0")
        await store.markRead()
        #expect(harness.service.calls.last == .markRead(upTo: .message("b92e06c8-cbf7-48fa-8679-165865dc3ed0")))
    }

    @Test("a slash command's controls are kept as the reply's blocks")
    func commandTurn() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()

        let sending = await harness.beginSending("/status")
        for event in try await capturedEvents(.sendJSON) {
            feed.yield(event)
        }
        await sending.value

        #expect(store.rows.map(\.message.content).first == "/status")
        let blocks = try #require(store.replyBlocks["d107b6fd-72a4-4f83-ad1e-8c67d79f2dcc"])
        #expect(blocks.count == 2)
        guard case .actions(let actions) = blocks[1] else {
            Issue.record("the second block is not the controls")
            return
        }
        #expect(actions.actions.first?.value == "nx:0:about_me_more")
    }

    @Test("stopping asks the server once; the turn still ends on its own done")
    func stop() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("How was my last run? One sentence.")

        await store.stop()
        await store.stop()
        #expect(store.isStopping)
        #expect(harness.service.calls.filter { $0 == .stop }.count == 1)

        for event in try await capturedEvents(.sendStream) {
            feed.yield(event)
        }
        await sending.value
        #expect(!store.isStopping)
        #expect(store.reply == nil)
    }

    @Test("an empty message is not sent, and a second message waits for the turn running here")
    func oneTurnAtATime() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()

        await store.send("")
        #expect(harness.service.calls == [.messages(window: .newest)])

        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("first")
        await store.send("second")
        #expect(harness.service.calls.filter { if case .send = $0 { true } else { false } }.count == 1)

        feed.finish()
        await sending.value
    }
}
