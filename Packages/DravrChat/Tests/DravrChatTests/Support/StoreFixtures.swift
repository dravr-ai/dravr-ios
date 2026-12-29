// ABOUTME: Pages and turns for the thread store tests, cut from the captures rather than written by hand.
// ABOUTME: A page is a capture's rows, or a prefix of them; a turn is a captured stream's own events.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

@testable import DravrChat

/// The group whose room the coach's captures were taken in.
let capturedGroupID = "e7eafbe0-daf2-5cda-bc43-55e8fd75afeb"

/// The personal thread the member's captures were taken in.
let capturedConversationID = "7e612e4e-43c7-4798-b1cd-dabd7b90e42d"

/// The events a captured stream carries, in order.
func capturedEvents(_ fixture: Fixture) async throws -> [TurnEvent] {
    var events: [TurnEvent] = []
    for try await event in TurnEvents(byteStream(try fixture.data())) {
        events.append(event)
    }
    return events
}

/// A page holding the first `count` rows of the captured personal thread: the question whose
/// turn failed first, then the interrupted notice the server stored in place of its reply.
func capturedPage(rows count: Int, awaiting: AwaitingReply? = nil) throws -> MessagePage {
    let rows = try Fixture.messagesAfterSend.decode(MessagePage.self).messages
    return MessagePage(messages: Array(rows.prefix(count)), feedback: [], hasMore: false, awaitingReply: awaiting)
}

/// The empty page of a thread no one has written in.
func emptyPage() throws -> MessagePage {
    try Fixture.messagesEmpty.decode(MessagePage.self)
}

/// The store under test with its scripted service and the clock its polling sleeps on.
@MainActor
struct StoreHarness {
    let service: ScriptedChatService
    let clock = ManualClock()
    let store: ThreadStore

    /// `leadTitle` makes the thread the reader's own, led by the agent of that title.
    init(page: MessagePage, groupID: String? = nil, transcript: RoomTranscript? = nil, leadTitle: String? = nil) {
        service = ScriptedChatService(page: page, transcript: transcript)
        let own = leadTitle.map { title in
            ThreadAddress(
                conversationID: capturedConversationID, groupID: nil, title: title, agentTitle: title,
                isPersonal: true, isOutsideApp: false)
        }
        store = ThreadStore(
            conversationID: capturedConversationID, groupID: groupID,
            lead: own.flatMap { [service] in ThreadLead(address: $0, service: service) }, service: service,
            policy: LiveUpdatePolicy(clock: clock))
    }

    /// Starts sending `content` and waits until its row is on screen and its turn has begun.
    func beginSending(_ content: String) async -> Task<Void, Never> {
        let store = store
        let sending = Task { await store.send(content) }
        await settle { store.reply != nil || store.failedTurn != nil }
        return sending
    }
}
