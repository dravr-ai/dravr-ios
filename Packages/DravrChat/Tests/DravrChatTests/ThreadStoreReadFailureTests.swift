// ABOUTME: An open thread's store when a read after the first one fails, or is only cancelled by the task that asked.
// ABOUTME: A cancelled read or read-marker mark is no failure; a read the network did not carry still says so.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@MainActor
@Suite("An open thread when a later read fails")
struct ThreadStoreReadFailureTests {
    /// The hosted-runner flake (dravr-ios CI run 46329100609): a turn no model answered ends, the
    /// view marks the thread read up to the row then on screen, and the read that follows the
    /// failure lands the server's rows in place of the pending one. The view's mark task is keyed
    /// on that row, so it is cancelled with its request still in flight; URL loading then throws
    /// `URLError.cancelled`, which read as "You're offline" over a server that was up.
    @Test("a read-marker mark the view cancels in flight, as when a read lands newer rows, is no failed read")
    func cancelledMark() async throws {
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
        let gate = harness.service.holdNextMark()

        let marking = Task { await store.markRead() }
        #expect(await settle { harness.service.calls.contains { if case .markRead = $0 { true } else { false } } })
        marking.cancel()
        gate.finish()
        await marking.value

        #expect(store.refreshError == nil)
    }

    @Test("a refresh the network did not carry still says so over the thread it leaves in place")
    func offlineRefresh() async throws {
        let harness = StoreHarness(page: try capturedPage(rows: 2))
        let store = harness.store
        await store.load()
        harness.service.queue(.failure(.transport(.offline)))

        await store.refresh()

        #expect(store.refreshError == .transport(.offline))
        #expect(store.rows.count == 2)
    }

    @Test("a refresh URL loading cancelled leaves no failure, and keeps the thread")
    func cancelledRefresh() async throws {
        let harness = StoreHarness(page: try capturedPage(rows: 2))
        let store = harness.store
        await store.load()
        harness.service.queue(.failure(.transport(.cancelled)))

        await store.refresh()

        #expect(store.refreshError == nil)
        #expect(store.rows.count == 2)
    }

    @Test("a first read cancelled before the server answered fails nothing, and the next load reads again")
    func cancelledFirstRead() async throws {
        let harness = StoreHarness(page: try capturedPage(rows: 2))
        let store = harness.store
        harness.service.queue(.failure(.transport(.cancelled)))

        await store.load()
        #expect(store.loadState == .idle)

        await store.load()
        #expect(store.loadState == .loaded)
        #expect(store.rows.count == 2)
    }
}
