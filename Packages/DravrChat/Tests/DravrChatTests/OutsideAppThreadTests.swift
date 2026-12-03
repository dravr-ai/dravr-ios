// ABOUTME: Tests which threads an outside app owns: an API key's or an A2A agent's, read here and answered from that app.
// ABOUTME: The address a list row opens carries it, so the thread screen disables its composer (dravr-platform carnet#1983).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Testing

/// The captured rooms list with every row's `channel_type` set to `channel`.
private func listOn(channel: String?) throws -> ConversationList {
    let document = try #require(try JSONSerialization.jsonObject(with: Fixture.roomsList.data()) as? [String: Any])
    let rows = try #require(document["conversations"] as? [[String: Any]]).map { row in
        var row = row
        row["channel_type"] = channel ?? NSNull()
        return row
    }
    let body = try JSONSerialization.data(withJSONObject: ["conversations": rows, "total": rows.count])
    return try WireCoding.makeDecoder().decode(ConversationList.self, from: body)
}

@Suite("An outside app's thread")
struct OutsideAppThreadTests {
    @Test("an API key's and an A2A agent's threads are an outside app's, and their address says so")
    func outsideChannels() throws {
        for channel in ["api", "a2a"] {
            let row = try #require(try listOn(channel: channel).conversations.first)
            #expect(row.isOutsideApp)
            #expect(ThreadAddress(row).isOutsideApp)
        }
    }

    @Test("a thread started in Dravr, or on no named channel, is the athlete's to answer")
    func firstPartyChannels() throws {
        for channel in ["web", "mobile", "telegram", nil] {
            let row = try #require(try listOn(channel: channel).conversations.first)
            #expect(!row.isOutsideApp)
            #expect(!ThreadAddress(row).isOutsideApp)
        }
    }
}
