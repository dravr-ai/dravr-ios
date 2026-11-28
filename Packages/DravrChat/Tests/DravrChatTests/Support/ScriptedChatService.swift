// ABOUTME: A ChatService whose reads answer from captures and whose sends a test plays frame by frame.
// ABOUTME: Records every call, so a store test can say what reached the server and in which order.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Synchronization

/// The chat routes, scripted.
///
/// A test double. It exists because a thread store's behaviour depends on timing the server
/// does not let a test choose: a read that lands mid-turn, a stream that breaks after its
/// third frame, a turn still running when the person leaves. Reads answer from wire captures
/// and sends hand back a stream the test feeds, so the store under test sees exactly what the
/// live service would yield. `LiveChatServiceTests` runs ``LiveChatService`` over the real
/// `URLSession` transport.
final class ScriptedChatService: ChatService, Sendable {
    /// A call the service received.
    enum Call: Equatable, Sendable {
        case messages(window: MessageWindow)
        case transcript(groupID: String, before: String?)
        case send(OutgoingMessage)
        case stop
        case markRead(upTo: String?)
    }

    private struct State {
        var pages: [Result<MessagePage, APIError>] = []
        var lastPage: MessagePage?
        var transcript: RoomTranscript?
        var sends: [Result<TurnEventStream, APIError>] = []
        var heldRead: AsyncStream<Void>?
        var calls: [Call] = []
    }

    private let state = Mutex(State())

    /// Creates the service.
    ///
    /// - Parameters:
    ///   - page: what every read of the messages answers until ``queue(_:)`` says otherwise.
    ///   - transcript: what every read of the room answers.
    init(page: MessagePage, transcript: RoomTranscript? = nil) {
        state.withLock {
            $0.lastPage = page
            $0.transcript = transcript
        }
    }

    /// Every call so far, in order.
    var calls: [Call] {
        state.withLock { $0.calls }
    }

    /// How many reads of the messages were made.
    var messageReads: Int {
        calls.filter { if case .messages = $0 { true } else { false } }.count
    }

    /// The answers of the next reads of the messages, in order; the last one keeps answering.
    func queue(_ answers: Result<MessagePage, APIError>...) {
        state.withLock { $0.pages.append(contentsOf: answers) }
    }

    /// Makes the next read of the messages wait until the returned gate is finished, so a test
    /// can act while that read is in flight.
    func holdNextRead() -> AsyncStream<Void>.Continuation {
        let (gate, opener) = AsyncStream<Void>.makeStream()
        state.withLock { $0.heldRead = gate }
        return opener
    }

    /// Makes the next send answer with a stream the test feeds, and returns its feed.
    func nextTurn() -> AsyncThrowingStream<TurnEvent, any Error>.Continuation {
        let (stream, continuation) = TurnEventStream.makeStream()
        state.withLock { $0.sends.append(.success(stream)) }
        return continuation
    }

    /// Makes the next send refused before its turn begins.
    func refuseNextTurn(_ error: APIError) {
        state.withLock { $0.sends.append(.failure(error)) }
    }

    func conversations(limit: Int, offset: Int) async throws(APIError) -> ConversationList {
        try Self.capture(.roomsList, as: ConversationList.self)
    }

    func roomConversation(groupID: String) async throws(APIError) -> Conversation {
        try Self.capture(.groupRoomHeld, as: Conversation.self)
    }

    /// A capture, decoded as the live service decodes a body.
    private static func capture<Value: Decodable>(_ fixture: Fixture, as type: Value.Type) throws(APIError) -> Value {
        do {
            return try fixture.decode(type)
        } catch {
            throw .decoding(type: String(describing: type), requestID: nil)
        }
    }

    func messages(conversationID: String, window: MessageWindow) async throws(APIError) -> MessagePage {
        let held = state.withLock { state in
            defer { state.heldRead = nil }
            return state.heldRead
        }
        if let held {
            for await _ in held {}
        }
        let answer: Result<MessagePage, APIError> = state.withLock { state in
            state.calls.append(.messages(window: window))
            if !state.pages.isEmpty {
                let next = state.pages.removeFirst()
                if case .success(let page) = next {
                    state.lastPage = page
                }
                return next
            }
            guard let page = state.lastPage else {
                return .failure(.signedOut)
            }
            return .success(page)
        }
        return try answer.get()
    }

    func transcript(groupID: String, before: String?, limit: Int) async throws(APIError) -> RoomTranscript {
        let transcript = state.withLock { state in
            state.calls.append(.transcript(groupID: groupID, before: before))
            return state.transcript
        }
        guard let transcript else {
            throw .server(ServerError(status: 403, code: .permissionDenied, message: "not a member"))
        }
        return transcript
    }

    func send(_ message: OutgoingMessage, to conversationID: String) async throws(APIError) -> TurnEventStream {
        let answer: Result<TurnEventStream, APIError> = state.withLock { state in
            state.calls.append(.send(message))
            return state.sends.isEmpty ? .failure(.transport(.offline)) : state.sends.removeFirst()
        }
        return try answer.get()
    }

    func stop(conversationID: String) async throws(APIError) -> Bool {
        state.withLock { $0.calls.append(.stop) }
        return true
    }

    func markRead(conversationID: String, upTo messageID: String?) async throws(APIError) {
        state.withLock { $0.calls.append(.markRead(upTo: messageID)) }
    }
}
