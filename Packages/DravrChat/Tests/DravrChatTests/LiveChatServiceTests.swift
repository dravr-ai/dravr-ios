// ABOUTME: LiveChatService on the real URLSession transport and the live session, answered from wire captures.
// ABOUTME: Pins each route's method, path, query and body, the room's paging, and a send's stream or single document.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Testing

/// Reads a turn's whole stream.
private func drain(_ events: TurnEventStream) async throws -> [TurnEvent] {
    var all: [TurnEvent] = []
    for try await event in events {
        all.append(event)
    }
    return all
}

@Suite("The chat routes on the live session")
struct LiveChatServiceTests {
    @Test("the conversation list is read signed, as the mobile app, one page at a time")
    func conversations() async throws {
        let answer = try StubResponse.json(200, .roomsList)
        let server = try ChatServer { _ in answer }

        let list = try await server.service.conversations(limit: 50, offset: 0)

        #expect(list.rooms.count == 1)
        let request = try #require(server.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/api/chat/conversations")
        #expect(request.query == ["limit": "50", "offset": "0"])
        #expect(request.header("Authorization") == "Bearer \(ChatServer.accessToken)")
        #expect(request.header("X-Client-Platform") == "mobile")
    }

    @Test(
        "a room's conversation is opened by a POST, whether the server opens it now or already held it",
        arguments: [(201, Fixture.groupRoomOpened), (200, Fixture.groupRoomHeld)])
    func roomConversation(status: Int, fixture: Fixture) async throws {
        let answer = try StubResponse.json(status, fixture)
        let server = try ChatServer { _ in answer }

        let conversation = try await server.service.roomConversation(groupID: "g-1")

        #expect(conversation == (try fixture.decode(Conversation.self)))
        let request = try #require(server.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == "/api/chat/groups/g-1/room")
        #expect(request.body.isEmpty)
    }

    @Test(
        "the personal thread is read with a GET, and an account with none reads as nil",
        arguments: [(Fixture.personal, true), (.personalNone, false)])
    func personal(fixture: Fixture, exists: Bool) async throws {
        let answer = try StubResponse.json(200, fixture)
        let server = try ChatServer { _ in answer }

        let thread = try await server.service.personalThread()

        let conversation = thread?.conversation
        #expect((thread != nil) == exists)
        #expect(thread?.agentTitle == nil, "the captures predate the title, as an older server's answer does")
        #expect(conversation?.personal ?? !exists)
        let request = try #require(server.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/api/chat/personal")
        #expect(request.query.isEmpty)
    }

    /// What an answer that holds a thread says of the agent that leads it.
    enum Titled: CaseIterable {
        case named, null, omitted
    }

    @Test(
        "the agent that leads the personal thread is read beside it, and one not named is none",
        arguments: Titled.allCases)
    func personalLead(titled: Titled) async throws {
        var body = try #require(
            try JSONSerialization.jsonObject(with: Fixture.personal.data()) as? [String: Any])
        switch titled {
        case .named: body["agent_title"] = "Road Running Agent"
        case .null: body["agent_title"] = NSNull()
        case .omitted: break
        }
        let answer = StubResponse.json(200, try JSONSerialization.data(withJSONObject: body))
        let server = try ChatServer { _ in answer }

        let thread = try #require(try await server.service.personalThread())

        let expected = titled == .named ? "Road Running Agent" : nil
        #expect(thread.agentTitle == expected)
        #expect(ThreadAddress(thread).agentTitle == expected)
        #expect(ThreadAddress(thread).isCallersOwn)
    }

    @Test("a topic in the personal thread is opened by a POST of an empty object, and answers the thread")
    func openPersonalTopic() async throws {
        let answer = try StubResponse.json(201, .personalTopicOpened)
        let server = try ChatServer { _ in answer }

        let conversation = try await server.service.openPersonalTopic()

        #expect(conversation == (try Fixture.personalTopicOpened.decode(OpenedTopic.self).conversation))
        #expect(conversation.personal)
        let request = try #require(server.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == "/api/chat/personal/topics")
        #expect(String(bytes: request.body, encoding: .utf8) == "{}")
        #expect(request.header("Content-Type") == "application/json")
    }

    @Test("the newest window is read bare; an older one names its cursor, its size and a peek")
    func messageWindows() async throws {
        let answer = try StubResponse.json(200, .coachRoomMessages)
        let server = try ChatServer { _ in answer }

        _ = try await server.service.messages(conversationID: "c-1", window: .newest)
        _ = try await server.service.messages(
            conversationID: "c-1", window: MessageWindow(before: "m-9", limit: 20, peek: true))

        #expect(
            server.requests.map(\.path) == [
                "/api/chat/conversations/c-1/messages", "/api/chat/conversations/c-1/messages",
            ])
        #expect(server.requests[0].query.isEmpty)
        #expect(server.requests[1].query == ["before": "m-9", "limit": "20", "peek": "true"])
    }

    @Test("a conversation the caller is not in is the server's typed 404")
    func notFound() async throws {
        let answer = try StubResponse.json(404, .notFound)
        let server = try ChatServer { _ in answer }

        await #expect(throws: APIError.self) {
            try await server.service.messages(conversationID: "c-1", window: .newest)
        }
        do {
            _ = try await server.service.messages(conversationID: "c-1", window: .newest)
        } catch {
            guard case .server(let refusal) = error else {
                Issue.record("the 404 is not the server's envelope")
                return
            }
            #expect(refusal.code == .resourceNotFound)
        }
    }

    @Test("a room with no history of its own is read one page back, the newest")
    func roomNewestPage() async throws {
        let answer = try StubResponse.json(200, .coachTranscript)
        let server = try ChatServer { _ in answer }

        let room = try await server.service.room(groupID: capturedGroupID, since: nil)

        #expect(room.entries.count == 4)
        #expect(room.members.count == 15)
        #expect(server.requests.map(\.query) == [["limit": "200"]])
        #expect(server.requests.first?.path == "/api/chat/groups/\(capturedGroupID)/transcript")
    }

    @Test("a full page that does not reach the caller's oldest row is followed by the page before it")
    func roomPaging() async throws {
        let older = try TranscriptPages.page(count: 3, startingAt: 0)
        let newer = try TranscriptPages.page(count: 200, startingAt: 3)
        let server = try ChatServer { request in
            .json(200, request.query["before"] == nil ? newer : older)
        }

        let room = try await server.service.room(groupID: "g-1", since: TranscriptPages.instant(of: 0))

        #expect(room.entries.count == 203)
        #expect(room.entries.first?.id == "entry-0")
        #expect(room.entries.last?.id == "entry-202")
        #expect(server.requests.map { $0.query["before"] } == [nil, "entry-3"])
    }

    @Test("a full page that already reaches the caller's oldest row is the last one read")
    func roomPagingStops() async throws {
        let full = try TranscriptPages.page(count: 200, startingAt: 0)
        let server = try ChatServer { _ in .json(200, full) }

        let room = try await server.service.room(groupID: "g-1", since: TranscriptPages.instant(of: 5))

        #expect(room.entries.count == 200)
        #expect(server.requests.count == 1)
    }

    @Test("a send asks for a stream, posts the message, and reads the turn as it arrives in pieces")
    func sendStream() async throws {
        let answer = try StubResponse.eventStream(.sendStream, chunkSize: 97)
        let server = try ChatServer { _ in answer }

        let events = try await drain(
            server.service.send(OutgoingMessage(content: "How was my last run?", origin: .chip), to: "c-1"))

        #expect(events.count == 6)
        #expect(events.last?.isTerminal == true)
        let request = try #require(server.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == "/api/chat/conversations/c-1/messages")
        #expect(request.header("Accept") == "text/event-stream, application/json")
        #expect(request.header("Content-Type") == "application/json")
        #expect(request.json == ["content": "How was my last run?", "origin": "chip"])
    }

    @Test("a send answered with one document reads as the same turn")
    func sendDocument() async throws {
        let answer = try StubResponse.json(200, .sendJSON)
        let server = try ChatServer { _ in answer }

        let events = try await drain(server.service.send(OutgoingMessage(content: "/status"), to: "c-1"))

        #expect(events.count == 3)
        #expect(server.requests.first?.json == ["content": "/status"])
    }

    @Test("a send refused before its turn begins throws the refusal, and no stream is handed back")
    func sendRefused() async throws {
        let answer = try StubResponse.json(404, .notFound)
        let server = try ChatServer { _ in answer }

        await #expect(throws: APIError.self) {
            _ = try await server.service.send(OutgoingMessage(content: "hello"), to: "c-1")
        }
    }

    @Test("stop reads whether a turn was stopped; the read marker names its row, a room entry or the newest")
    func stopAndRead() async throws {
        let server = try ChatServer { request in
            request.path.hasSuffix("/stop") ? .json(200, Data(#"{"stopped":true}"#.utf8)) : .noContent
        }

        let stopped = try await server.service.stop(conversationID: "c-1")
        try await server.service.markRead(conversationID: "c-1", upTo: .message("m-3"))
        try await server.service.markRead(conversationID: "c-1", upTo: nil)
        try await server.service.markRead(conversationID: "c-1", upTo: .entry("t-9"))

        #expect(stopped)
        #expect(
            server.requests.map(\.path) == [
                "/api/chat/conversations/c-1/stop", "/api/chat/conversations/c-1/read",
                "/api/chat/conversations/c-1/read", "/api/chat/conversations/c-1/read",
            ])
        #expect(server.requests.allSatisfy { $0.method == "POST" })
        #expect(server.requests[1].json == ["up_to_message_id": "m-3"])
        #expect(server.requests[2].body.isEmpty)
        #expect(server.requests[3].json == ["up_to_entry_id": "t-9"])
    }
}
