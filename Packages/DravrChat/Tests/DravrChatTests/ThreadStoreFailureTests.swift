// ABOUTME: An open thread's store when a turn goes wrong, when a reply is awaited, and when the app comes back.
// ABOUTME: Refusal, failure frame, lost stream, cancellation and retry; the four-second poll on a hand-driven clock.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@MainActor
@Suite("An open thread when a turn goes wrong")
struct ThreadStoreFailureTests {
    @Test("a send the network never carried keeps its row, offers a retry, and the retry lands the turn")
    func refusedThenRetried() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        harness.service.refuseNextTurn(.transport(.offline))

        await store.send("How was my last run? One sentence.")

        let failed = try #require(store.failedTurn)
        #expect(failed.reason == .refused(.transport(.offline)))
        #expect(failed.isRetryable)
        #expect(store.rows.map(\.id) == [failed.question.id])

        let feed = harness.service.nextTurn()
        for event in try await capturedEvents(.sendStream) {
            feed.yield(event)
        }
        await store.retry()

        #expect(store.failedTurn == nil)
        #expect(
            store.rows.map(\.id) == ["e8da63d0-f797-4b5e-99c4-7f54bac3ddfd", "85ef69e3-db41-424b-8fd0-10db3aa87e85"])
        let sends = harness.service.calls.filter { if case .send = $0 { true } else { false } }
        #expect(sends.count == 2)
    }

    @Test("a refusal a retry would only repeat is not offered again")
    func refusedForGood() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let refusal = APIError.server(ServerError(status: 403, code: .permissionDenied, message: "m"))
        harness.service.refuseNextTurn(refusal)

        await store.send("hello")
        await store.retry()

        #expect(store.failedTurn?.reason == .refused(refusal))
        #expect(store.failedTurn?.isRetryable == false)
        #expect(harness.service.calls.filter { if case .send = $0 { true } else { false } }.count == 1)
    }

    @Test("a failed turn whose question and notice the server stored comes down on the read that follows")
    func failureSettledByRead() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        harness.service.queue(.success(try capturedPage(rows: 2)))
        let feed = harness.service.nextTurn()

        let sending = await harness.beginSending("How was my last run? One sentence.")
        for event in try await capturedEvents(.sendFailedStream) {
            feed.yield(event)
        }
        await sending.value

        #expect(store.failedTurn == nil)
        #expect(store.rows.map(\.message.finishReason) == [nil, FinishReason.interrupted])
    }

    @Test("a failed turn the server holds nothing of stays, with its own row, and is retryable when transient")
    func failureStands() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()

        let sending = await harness.beginSending("How was my last run? One sentence.")
        for event in try await capturedEvents(.sendFailedStream) {
            feed.yield(event)
        }
        await sending.value

        let failed = try #require(store.failedTurn)
        guard case .failed(let failure) = failed.reason else {
            Issue.record("the failure is not the turn's failed frame")
            return
        }
        #expect(failure.code == .resourceUnavailable)
        #expect(failed.isRetryable)
        #expect(store.rows.map(\.id) == [failed.question.id])
    }

    @Test("a stream lost after the server took the question is not offered for a second send")
    func lostAfterQuestion() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        harness.service.queue(.success(try capturedPage(rows: 1)))
        let feed = harness.service.nextTurn()

        let sending = await harness.beginSending("How was my last run? One sentence.")
        feed.finish(throwing: TurnStreamError.connectionLost)
        await sending.value

        let failed = try #require(store.failedTurn)
        #expect(failed.reason == .stream(.connectionLost))
        #expect(!failed.isRetryable)
        // The server's own row stands for the question; the client's copy is gone.
        #expect(store.rows.map(\.id) == ["5eabd8c4-712c-42a6-bcdc-54851098974c"])
    }

    @Test("a body that ends with no terminal frame is a failure no retry is offered for")
    func endedWithoutReply() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()

        let sending = await harness.beginSending("hello")
        feed.finish()
        await sending.value

        #expect(store.failedTurn?.reason == .stream(.endedWithoutReply))
        #expect(store.failedTurn?.isRetryable == false)
    }

    @Test("cancelling the sending task ends the turn here without a read; the server finishes it regardless")
    func cancelled() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        _ = harness.service.nextTurn()

        let sending = await harness.beginSending("hello")
        sending.cancel()
        await sending.value

        #expect(store.reply == nil)
        #expect(store.failedTurn?.reason == .stream(.cancelled))
        #expect(store.failedTurn?.isRetryable == false)
        #expect(harness.service.messageReads == 1)
    }
}

@MainActor
@Suite("An open thread's live updates")
struct ThreadStoreLiveTests {
    @Test("a reply the server is still writing is read for every four seconds until it lands")
    func pollsWhileAwaited() async throws {
        let question = try capturedPage(rows: 1).messages[0]
        let awaiting = AwaitingReply(questionID: question.id, askedAt: question.createdAt)
        let harness = StoreHarness(page: try capturedPage(rows: 1, awaiting: awaiting))
        let store = harness.store
        let clock = harness.clock

        await store.load()
        #expect(store.awaitingSince == question.createdAt)
        #expect(await settle { clock.sleeperCount == 1 })

        clock.advance(by: .seconds(4))
        #expect(await settle { harness.service.messageReads == 2 })
        harness.service.queue(.success(try capturedPage(rows: 2)))
        #expect(await settle { clock.sleeperCount == 1 })
        clock.advance(by: .seconds(4))
        #expect(await settle { harness.service.messageReads == 3 })

        #expect(await settle { store.awaitingSince == nil })
        #expect(store.rows.count == 2)
        #expect(await settle { clock.sleeperCount == 0 })
    }

    @Test("an awaited reply already in the rows read is not awaited, whatever the flag says")
    func awaitedButLanded() async throws {
        let page = try capturedPage(rows: 2)
        let awaiting = AwaitingReply(questionID: page.messages[0].id, askedAt: page.messages[0].createdAt)
        let harness = StoreHarness(page: try capturedPage(rows: 2, awaiting: awaiting))

        await harness.store.load()

        #expect(harness.store.awaitingSince == nil)
        #expect(harness.clock.sleeperCount == 0)
    }

    @Test("returning to the foreground reads the thread once; leaving it reads nothing")
    func foreground() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()

        await store.setForeground(false)
        #expect(harness.service.messageReads == 1)
        await store.setForeground(true)
        #expect(harness.service.messageReads == 2)
        await store.setForeground(true)
        #expect(harness.service.messageReads == 2)
    }

    @Test("a thread in the background does not poll an awaited reply")
    func backgroundDoesNotPoll() async throws {
        let question = try capturedPage(rows: 1).messages[0]
        let awaiting = AwaitingReply(questionID: question.id, askedAt: question.createdAt)
        let harness = StoreHarness(page: try capturedPage(rows: 1, awaiting: awaiting))
        await harness.store.load()
        #expect(await settle { harness.clock.sleeperCount == 1 })

        await harness.store.setForeground(false)
        harness.clock.advance(by: .seconds(4))
        await settle { false }

        #expect(harness.service.messageReads == 1)
    }
}
