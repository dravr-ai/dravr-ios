// ABOUTME: Tests the starters an empty thread offers: the route that reads them, the store that holds them, and a tap.
// ABOUTME: A tap sends the starter's postback under its label; a read that fails leaves no starter.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

@Suite("The starters of an empty thread")
@MainActor
struct ThreadStartersTests {
    @Test("the starters are read with a signed GET and kept in the server's slot order")
    func liveRoute() async throws {
        let answer = try StubResponse.json(200, .starters)
        let server = try ChatServer { _ in answer }

        let starters = try await server.service.starters()

        #expect(starters.map(\.id) == ["about_me_more", "connect", "fuel"])
        #expect(starters.map(\.label) == ["Finish my profile", "Connect my watch", "Fuel a long ride"])
        #expect(starters.map(\.postback) == ["uc:0:about_me_more", "uc:1:connect", "uc:2:fuel"])
        let request = try #require(server.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/api/chat/starters")
        #expect(request.query.isEmpty)
        #expect(request.header("Authorization") == "Bearer \(ChatServer.accessToken)")
    }

    @Test("an empty thread holds the starters the server offers once they are read, and reads them each time")
    func storeHoldsTheStarters() async throws {
        let harness = StoreHarness(page: try emptyPage())
        await harness.store.load()
        #expect(harness.store.starters.isEmpty)

        await harness.store.loadStarters()
        await harness.store.loadStarters()

        #expect(harness.store.starters == (try Fixture.starters.decode(OfferedStarters.self).starters))
        #expect(harness.service.calls.count { $0 == .starters } == 2)
    }

    @Test("a read of the starters that fails leaves none, even after an earlier one")
    func failedReadLeavesNone() async throws {
        let harness = StoreHarness(page: try emptyPage())
        await harness.store.load()
        await harness.store.loadStarters()
        #expect(!harness.store.starters.isEmpty)

        harness.service.answerStarters(.failure(.transport(.offline)))
        await harness.store.loadStarters()

        #expect(harness.store.starters.isEmpty)
    }

    @Test("a tapped starter sends its postback as a chip, and the thread shows its label meanwhile")
    func tapSendsThePostback() async throws {
        let harness = StoreHarness(page: try emptyPage())
        await harness.store.load()
        await harness.store.loadStarters()
        let starter = try #require(harness.store.starters.first)
        let turn = harness.service.nextTurn()

        let sending = Task { await harness.store.send(starter.postback, display: starter.label, origin: .chip) }
        #expect(await settle { harness.store.reply != nil })

        #expect(harness.service.calls.contains(.send(OutgoingMessage(content: "uc:0:about_me_more", origin: .chip))))
        #expect(harness.store.rows.last?.message.content == "Finish my profile")
        turn.finish()
        await sending.value
    }
}
