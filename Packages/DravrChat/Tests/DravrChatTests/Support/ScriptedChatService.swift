// ABOUTME: A ChatService whose reads answer from captures and whose sends a test plays frame by frame.
// ABOUTME: Records every call, so a store test can say what reached the server and in which order.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Synchronization

/// The answer of `POST /api/chat/personal/topics`, as a capture holds it.
struct OpenedTopic: Decodable {
    let conversation: Conversation
}

/// The answer of `GET /api/chat/starters`, as its fixture holds it.
struct OfferedStarters: Decodable {
    let starters: [ChatStarter]
}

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
        case markRead(upTo: ReadMark?)
        case conversations(limit: Int)
        case personal
        case openPersonalTopic
        case athleteThread(athleteUserID: String, groupID: String)
        case roomConversation(groupID: String)
        case starters
    }

    private struct State {
        var pages: [Result<MessagePage, APIError>] = []
        var lastPage: MessagePage?
        var transcript: RoomTranscript?
        var sends: [Result<TurnEventStream, APIError>] = []
        var heldRead: AsyncStream<Void>?
        var lists: [Result<ConversationList, APIError>] = []
        var heldList: AsyncStream<Void>?
        var heldMark: AsyncStream<Void>?
        var personal: [Result<PersonalThread?, APIError>] = [.success(nil)]
        var heldPersonal: AsyncStream<Void>?
        var openedTopic: Result<Conversation, APIError>?
        var athleteThread: Result<Conversation, APIError>?
        var starters: Result<[ChatStarter], APIError>?
        var pagesByConversation: [String: [Result<MessagePage, APIError>]] = [:]
        var sendTargets: [String] = []
        var readTargets: [String] = []
        var stopTargets: [String] = []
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

    /// The conversation each send went to, in order.
    var sendTargets: [String] {
        state.withLock { $0.sendTargets }
    }

    /// The conversation each read of the messages asked for, in order.
    var readTargets: [String] {
        state.withLock { $0.readTargets }
    }

    /// The conversation each stop went to, in order.
    var stopTargets: [String] {
        state.withLock { $0.stopTargets }
    }

    /// What every read of `conversationID`'s messages answers, ahead of the queue the other
    /// conversations read: a coach's work thread beside their room.
    func answerMessages(of conversationID: String, with page: MessagePage) {
        answerMessages(of: conversationID, with: .success(page))
    }

    /// The answers of the next reads of `conversationID`'s messages, in order; the last one keeps
    /// answering.
    func answerMessages(of conversationID: String, with answers: Result<MessagePage, APIError>...) {
        state.withLock { $0.pagesByConversation[conversationID] = answers }
    }

    /// What opening the coach's thread about an athlete answers; until a test says, the subject
    /// thread of the `coach.rooms-list-after` capture.
    func answerAthleteThread(_ answer: Result<Conversation, APIError>) {
        state.withLock { $0.athleteThread = answer }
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

    /// Makes the next read of the conversation list wait, once it is recorded in ``calls``, until
    /// the returned gate is finished; it then answers what is queued at that moment.
    func holdNextList() -> AsyncStream<Void>.Continuation {
        let (gate, opener) = AsyncStream<Void>.makeStream()
        state.withLock { $0.heldList = gate }
        return opener
    }

    /// Makes the next mark of the read marker wait, once it is recorded in ``calls``, until the
    /// returned gate is finished, so a test can cancel the task that asked while it is in flight.
    func holdNextMark() -> AsyncStream<Void>.Continuation {
        let (gate, opener) = AsyncStream<Void>.makeStream()
        state.withLock { $0.heldMark = gate }
        return opener
    }

    /// Makes the next send answer with a stream the test feeds, and returns its feed.
    func nextTurn() -> AsyncThrowingStream<TurnEvent, any Error>.Continuation {
        let (stream, continuation) = TurnEventStream.makeStream()
        state.withLock { $0.sends.append(.success(stream)) }
        return continuation
    }

    /// The answers of the next reads of the conversation list, in order; once they run out, the
    /// list reads as the one-room capture.
    func queueLists(_ answers: Result<ConversationList, APIError>...) {
        state.withLock { $0.lists.append(contentsOf: answers) }
    }

    /// The answers of the next reads of the personal thread, in order; the last one keeps answering.
    /// The capture of an account with none until a test says otherwise.
    func answerPersonal(_ answers: Result<PersonalThread?, APIError>...) {
        state.withLock { $0.personal = answers }
    }

    /// Makes the next read of the personal thread wait, once it is recorded in ``calls`` with the
    /// answer it will give, until the returned gate is finished.
    func holdNextPersonal() -> AsyncStream<Void>.Continuation {
        let (gate, opener) = AsyncStream<Void>.makeStream()
        state.withLock { $0.heldPersonal = gate }
        return opener
    }

    /// What opening a topic in the personal thread answers; until a test says, the personal
    /// thread of the `personal-after-send` capture.
    func answerOpenTopic(_ answer: Result<Conversation, APIError>) {
        state.withLock { $0.openedTopic = answer }
    }

    /// What every read of the starters answers; until a test says, the `starters` capture.
    func answerStarters(_ answer: Result<[ChatStarter], APIError>) {
        state.withLock { $0.starters = answer }
    }

    /// Makes the next send refused before its turn begins.
    func refuseNextTurn(_ error: APIError) {
        state.withLock { $0.sends.append(.failure(error)) }
    }

    func conversations(limit: Int, offset: Int) async throws(APIError) -> ConversationList {
        let held = state.withLock { state in
            state.calls.append(.conversations(limit: limit))
            defer { state.heldList = nil }
            return state.heldList
        }
        if let held {
            for await _ in held {}
            // URL loading cancels the request of a task cancelled while it waited on the server.
            if Task.isCancelled {
                throw .transport(.cancelled)
            }
        }
        let queued: Result<ConversationList, APIError>? = state.withLock { state in
            state.lists.isEmpty ? nil : state.lists.removeFirst()
        }
        if let queued {
            return try queued.get()
        }
        return try Self.capture(.roomsList, as: ConversationList.self)
    }

    func personalThread() async throws(APIError) -> PersonalThread? {
        let (answer, held) = state.withLock { state in
            state.calls.append(.personal)
            defer { state.heldPersonal = nil }
            let answer = state.personal.count > 1 ? state.personal.removeFirst() : state.personal[0]
            return (answer, state.heldPersonal)
        }
        if let held {
            for await _ in held {}
        }
        return try answer.get()
    }

    func openPersonalTopic() async throws(APIError) -> Conversation {
        let answer = state.withLock { state in
            state.calls.append(.openPersonalTopic)
            return state.openedTopic
        }
        if let answer {
            return try answer.get()
        }
        return try Self.capture(.personalTopicOpened, as: OpenedTopic.self).conversation
    }

    func roomConversation(groupID: String) async throws(APIError) -> Conversation {
        state.withLock { $0.calls.append(.roomConversation(groupID: groupID)) }
        return try Self.capture(.groupRoomHeld, as: Conversation.self)
    }

    func athleteThread(athleteUserID: String, groupID: String) async throws(APIError) -> Conversation {
        let answer = state.withLock { state in
            state.calls.append(.athleteThread(athleteUserID: athleteUserID, groupID: groupID))
            return state.athleteThread
        }
        if let answer {
            return try answer.get()
        }
        return try Self.capture(.coachAthleteThread, as: Conversation.self)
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
            state.readTargets.append(conversationID)
            if var answers = state.pagesByConversation[conversationID], let next = answers.first {
                if answers.count > 1 {
                    answers.removeFirst()
                    state.pagesByConversation[conversationID] = answers
                }
                return next
            }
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
            state.sendTargets.append(conversationID)
            return state.sends.isEmpty ? .failure(.transport(.offline)) : state.sends.removeFirst()
        }
        return try answer.get()
    }

    func stop(conversationID: String) async throws(APIError) -> Bool {
        state.withLock {
            $0.calls.append(.stop)
            $0.stopTargets.append(conversationID)
        }
        return true
    }

    func starters() async throws(APIError) -> [ChatStarter] {
        let answer = state.withLock { state in
            state.calls.append(.starters)
            return state.starters
        }
        if let answer {
            return try answer.get()
        }
        return try Self.capture(.starters, as: OfferedStarters.self).starters
    }

    func markRead(conversationID: String, upTo mark: ReadMark?) async throws(APIError) {
        let held = state.withLock { state in
            state.calls.append(.markRead(upTo: mark))
            defer { state.heldMark = nil }
            return state.heldMark
        }
        if let held {
            for await _ in held {}
            // URL loading cancels the request of a task cancelled while it waited on the server.
            if Task.isCancelled {
                throw .transport(.cancelled)
            }
        }
    }
}
