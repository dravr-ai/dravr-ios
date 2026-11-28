// ABOUTME: The live chat turn: one real message through SessionManager.open, read as progress, block and done frames.
// ABOUTME: Compiled only when DRAVR_LIVE_STREAM=1 as well as DRAVR_LIVE_BASE_URL, because each run costs one LLM turn.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if DRAVR_LIVE_STREAM
    import DravrAPI
    import Foundation
    import Testing

    /// The body of `POST /api/chat/personal/topics`. The test sends the topic's first line itself,
    /// so the agent's welcome, a second LLM turn, is not posted.
    private struct OpenTopic: Encodable {
        let athleteSpeaksFirst = true

        enum CodingKeys: String, CodingKey {
            case athleteSpeaksFirst = "athlete_speaks_first"
        }
    }

    /// The topic the server opened, reduced to the thread it lives in.
    private struct OpenedTopic: Decodable {
        struct Conversation: Decodable {
            let id: String
            let personal: Bool
        }

        let conversation: Conversation
    }

    /// The body of a chat send.
    private struct Send: Encodable {
        let content: String
    }

    /// One stage report of the turn's pipeline, reduced to its kind.
    private struct Progress: Decodable {
        let kind: String
    }

    /// A message of a turn envelope, reduced to what proves it decoded.
    private struct TurnMessage: Decodable {
        let id: String
        let role: String
        let content: String
        let createdAt: Date

        enum CodingKeys: String, CodingKey {
            case id, role, content
            case createdAt = "created_at"
        }
    }

    /// The assistant's side of a turn envelope: its message and the blocks the reply resolved to,
    /// kept whole so the streamed blocks are compared with them member for member, text included.
    private struct TurnAssistant: Decodable {
        let message: TurnMessage
        let blocks: [JSONValue]
    }

    /// The `done` frame: the whole turn envelope, the same body the blocking send answers with.
    private struct TurnEnvelope: Decodable {
        let turnID: String
        let userMessage: TurnMessage
        let assistant: TurnAssistant
        let conversationUpdatedAt: Date

        enum CodingKeys: String, CodingKey {
            case assistant
            case turnID = "turn_id"
            case userMessage = "user_message"
            case conversationUpdatedAt = "conversation_updated_at"
        }
    }

    /// Sends one message to the signed-in account's personal thread and reads the answer as the
    /// app does: `SessionManager.open`, the live `URLSessionTransport`, `EventStreamBody`.
    ///
    /// It needs everything the session suite needs, plus `DRAVR_LIVE_STREAM=1` and a server whose
    /// LLM provider answers. A `failed` frame (the provider down, a 503) fails the test with the
    /// server's sanitized reason.
    @Suite("Live chat stream", .serialized)
    @MainActor
    struct LiveChatStreamTests {
        private static let frameProgress = "progress"
        private static let frameBlock = "block"
        private static let frameDone = "done"
        private static let frameFailed = "failed"
        private static let question = "Reply with one short sentence: what can you help me with?"

        private let store = KeychainStore(service: "ai.dravr.app.live-tests.\(UUID().uuidString)")

        /// Same reasoning as `LiveSessionTests.removeAll`.
        private func removeAll() {
            for key in [SecureStoreKey.accessToken, .refreshToken, .user, .appAttestKeyID] {
                try? store.remove(key)
            }
        }

        /// The bound on one run. The server sends a keepalive every 15 s, so a turn that stalls
        /// keeps the connection's idle timer from ever firing; the trait ends the test instead.
        @Test(
            "one chat turn streams progress, then blocks, then a done envelope that decodes",
            .timeLimit(.minutes(3)))
        func oneTurn() async throws {
            let environment = try LiveEnvironment.load()
            defer { removeAll() }
            let session = environment.session(store: store)
            let model = SessionModel(
                session: session, configuration: environment.configuration, locale: environment.locale)
            await model.signIn(
                presenting: ScriptedHostedPage(email: environment.email, password: environment.password))
            #expect(model.signInError == nil)
            _ = try #require(model.state.user, "the sign-in must end signed in")
            // Signing out revokes the refresh-token family on the server, so a run leaves no live
            // session behind, whether the turn passed or threw.
            do {
                try await sendOneTurn(session)
            } catch {
                await session.signOut()
                throw error
            }
            await session.signOut()
        }

        /// Opens a topic in the personal thread, sends the question as an event stream and checks
        /// the frames that answer it.
        private func sendOneTurn(_ session: SessionManager) async throws {
            let opened = try await session.send(
                APIRequest(.post, "/api/chat/personal/topics", body: try .json(encoding: OpenTopic())))
            let thread = try opened.decode(OpenedTopic.self).conversation
            #expect(thread.personal)

            let stream = try await session.open(
                APIRequest(
                    .post, "/api/chat/conversations/\(thread.id)/messages",
                    body: try .json(encoding: Send(content: Self.question)), accept: .eventStream))
            #expect(stream.status == 200)
            #expect(stream.requestID != nil, "the server stamps x-request-id on every response")

            var events: [ServerSentEvent] = []
            for try await element in stream.body {
                guard case .event(let event) = element else {
                    Issue.record("a typed message must be answered with an event stream, not one document")
                    return
                }
                events.append(event)
            }
            try expectTurn(events)
        }

        /// Checks the frames of one finished turn: progress before the first block, at least one
        /// block, and `done` once, last, carrying the envelope the blocks came from.
        private func expectTurn(_ events: [ServerSentEvent]) throws {
            let names = events.map(\.event)
            if let failed = events.first(where: { $0.event == Self.frameFailed }) {
                Issue.record("the turn failed: \(failed.data)")
                return
            }
            let firstBlock = try #require(names.firstIndex(of: Self.frameBlock), "the reply must stream a block")
            let firstProgress = try #require(
                names.firstIndex(of: Self.frameProgress), "the pipeline must report progress")
            #expect(firstProgress < firstBlock, "progress is reported before the reply's blocks")
            for progress in events where progress.event == Self.frameProgress {
                #expect(!(try progress.decode(Progress.self).kind.isEmpty))
            }
            #expect(names.filter { $0 == Self.frameDone }.count == 1, "a turn ends on exactly one done frame")
            let done = try #require(events.last)
            #expect(done.event == Self.frameDone, "done is the last frame")

            let envelope = try done.decode(TurnEnvelope.self)
            let streamed = try events.filter { $0.event == Self.frameBlock }.map { try $0.decode(JSONValue.self) }
            #expect(streamed.allSatisfy { !($0["type"]?.stringValue ?? "").isEmpty }, "every block names its type")
            #expect(!envelope.turnID.isEmpty)
            #expect(envelope.userMessage.role == "user")
            #expect(envelope.userMessage.content == Self.question)
            #expect(envelope.assistant.message.role == "assistant")
            #expect(!envelope.assistant.message.content.isEmpty)
            #expect(envelope.assistant.message.createdAt >= envelope.userMessage.createdAt)
            #expect(envelope.conversationUpdatedAt >= envelope.userMessage.createdAt)
            #expect(envelope.assistant.blocks == streamed, "the streamed blocks are the envelope's blocks")
        }
    }
#endif
