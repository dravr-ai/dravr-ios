// ABOUTME: The chat routes on the live session: every call goes through SessionManager, which refreshes and retries.
// ABOUTME: A send opens the response body as a stream and hands back its typed turn events.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import Foundation

/// The paths and query names of the chat routes.
enum ChatRoute {
    static let conversations = "/api/chat/conversations"
    static let personal = "/api/chat/personal"
    static let personalTopics = "/api/chat/personal/topics"
    static let starters = "/api/chat/starters"

    static func messages(_ conversationID: String) -> String {
        "\(conversations)/\(conversationID)/messages"
    }

    static func read(_ conversationID: String) -> String {
        "\(conversations)/\(conversationID)/read"
    }

    static func stop(_ conversationID: String) -> String {
        "\(conversations)/\(conversationID)/stop"
    }

    static func room(_ groupID: String) -> String {
        "/api/chat/groups/\(groupID)/room"
    }

    static func athleteThread(_ athleteUserID: String) -> String {
        "/api/chat/athletes/\(athleteUserID)/thread"
    }

    static func transcript(_ groupID: String) -> String {
        "/api/chat/groups/\(groupID)/transcript"
    }

    enum Query {
        static let limit = "limit"
        static let offset = "offset"
        static let before = "before"
        static let peek = "peek"
        static let peekValue = "true"
    }
}

/// The body of `POST /api/chat/conversations/{id}/read`: one of its two fields, never both.
private struct MarkRead: Encodable {
    let mark: ReadMark

    private enum CodingKeys: String, CodingKey {
        case upToMessageID = "up_to_message_id"
        case upToEntryID = "up_to_entry_id"
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch mark {
        case .message(let messageID):
            try container.encode(messageID, forKey: .upToMessageID)
        case .entry(let entryID):
            try container.encode(entryID, forKey: .upToEntryID)
        }
    }
}

/// The answer of `GET /api/chat/personal`: the thread, or `null` when the caller has none, and beside
/// it the title of the agent that leads it. A server from before the title omits the key.
private struct PersonalAnswer: Decodable {
    let conversation: Conversation?
    let agentTitle: String?

    private enum CodingKeys: String, CodingKey {
        case conversation
        case agentTitle = "agent_title"
    }
}

/// The body of `POST /api/chat/personal/topics`: no agent named, so the thread keeps its own, and
/// the agent's welcome is posted, since the person has not written anything yet.
private struct OpenTopic: Encodable {}

/// The answer of `POST /api/chat/personal/topics`: the thread as it stands with the topic open.
/// Its divider row, when there is one, is read back with the thread's messages.
private struct OpenTopicAnswer: Decodable {
    let conversation: Conversation
}

/// The body of `POST /api/chat/athletes/{id}/thread`: the group the coach acts under.
private struct OpenAthleteThread: Encodable {
    let groupID: String

    private enum CodingKeys: String, CodingKey {
        case groupID = "group_id"
    }
}

/// The answer of `POST /api/chat/conversations/{id}/stop`.
private struct StopAnswer: Decodable {
    let stopped: Bool
}

/// ``ChatService`` on the signed-in session.
public struct LiveChatService: ChatService {
    private let session: SessionManager

    /// Creates the service over the session that owns the tokens.
    public init(session: SessionManager) {
        self.session = session
    }

    /// One page of the conversations the caller is in.
    public func conversations(limit: Int, offset: Int) async throws(APIError) -> ConversationList {
        let query = [
            FormField(ChatRoute.Query.limit, String(limit)), FormField(ChatRoute.Query.offset, String(offset)),
        ]
        return try await session.send(APIRequest(.get, ChatRoute.conversations, query: query))
            .decode(ConversationList.self)
    }

    /// The caller's personal thread and who leads it, or `nil` when they have none yet.
    public func personalThread() async throws(APIError) -> PersonalThread? {
        let answer = try await session.send(APIRequest(.get, ChatRoute.personal)).decode(PersonalAnswer.self)
        return answer.conversation.map { PersonalThread(conversation: $0, agentTitle: answer.agentTitle) }
    }

    /// Opens a topic in the caller's personal thread, forging the thread when they have none.
    public func openPersonalTopic() async throws(APIError) -> Conversation {
        try await session.send(APIRequest(.post, ChatRoute.personalTopics, body: try .json(encoding: OpenTopic())))
            .decode(OpenTopicAnswer.self).conversation
    }

    /// The caller's conversation in a group's room.
    public func roomConversation(groupID: String) async throws(APIError) -> Conversation {
        try await session.send(APIRequest(.post, ChatRoute.room(groupID))).decode(Conversation.self)
    }

    /// The coach's own thread about one athlete of a group they coach.
    public func athleteThread(athleteUserID: String, groupID: String) async throws(APIError) -> Conversation {
        let body = try RequestBody.json(encoding: OpenAthleteThread(groupID: groupID))
        return try await session.send(APIRequest(.post, ChatRoute.athleteThread(athleteUserID), body: body))
            .decode(Conversation.self)
    }

    /// One window of a conversation's messages.
    public func messages(conversationID: String, window: MessageWindow) async throws(APIError) -> MessagePage {
        var query: [FormField] = []
        if let limit = window.limit {
            query.append(FormField(ChatRoute.Query.limit, String(limit)))
        }
        if let before = window.before {
            query.append(FormField(ChatRoute.Query.before, before))
        }
        if window.peek {
            query.append(FormField(ChatRoute.Query.peek, ChatRoute.Query.peekValue))
        }
        return try await session.send(APIRequest(.get, ChatRoute.messages(conversationID), query: query))
            .decode(MessagePage.self)
    }

    /// One page of a group room's transcript.
    public func transcript(groupID: String, before: String?, limit: Int) async throws(APIError) -> RoomTranscript {
        var query = [FormField(ChatRoute.Query.limit, String(limit))]
        if let before {
            query.append(FormField(ChatRoute.Query.before, before))
        }
        return try await session.send(APIRequest(.get, ChatRoute.transcript(groupID), query: query))
            .decode(RoomTranscript.self)
    }

    /// Sends `message` and returns the turn's events as they arrive.
    public func send(_ message: OutgoingMessage, to conversationID: String) async throws(APIError) -> TurnEventStream {
        let request = APIRequest(
            .post, ChatRoute.messages(conversationID), body: try .json(encoding: message), accept: .eventStream)
        let bytes = try await session.open(request).bytes
        return TurnEventStream { continuation in
            // The body is read by its own task so the events reach whoever iterates the stream;
            // ending the iteration cancels the read, which closes the connection. The server
            // finishes the turn regardless.
            let reader = Task {
                do {
                    for try await event in TurnEvents(bytes) {
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in reader.cancel() }
        }
    }

    /// Stops the turn answering the caller's latest question.
    public func stop(conversationID: String) async throws(APIError) -> Bool {
        try await session.send(APIRequest(.post, ChatRoute.stop(conversationID))).decode(StopAnswer.self).stopped
    }

    /// The starters an empty thread of the caller's own offers.
    public func starters() async throws(APIError) -> [ChatStarter] {
        try await session.send(APIRequest(.get, ChatRoute.starters)).decode(StarterList.self).starters
    }

    /// Advances the caller's read marker.
    public func markRead(conversationID: String, upTo mark: ReadMark?) async throws(APIError) {
        let body: RequestBody =
            if let mark {
                try .json(encoding: MarkRead(mark: mark))
            } else {
                .none
            }
        _ = try await session.send(APIRequest(.post, ChatRoute.read(conversationID), body: body))
    }
}
