// ABOUTME: The routes a signed-in athlete's thread reaches, answered from a script: sign-in, home, the thread, its turns.
// ABOUTME: Keeps the thread's rows, so a finished turn is read back as stored, and logs each request for the assertions.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// How the next turn sent to the scripted server goes.
enum TurnScript: Sendable {
    /// Waits on `hold` before any frame, reports a stage, streams `reply` in `slices` pieces
    /// `pace` apart, then ends on `done` with the reply stored.
    case reply(String, hold: Gate?, slices: Int, pace: Duration)
    /// Ends on the `failed` frame the server streams when no model is reachable. The server keeps
    /// the question and files its own apology as the reply (`finish_reason` `interrupted`), as the
    /// live suite saw it do (LiveTests/LiveTurnTests.swift), so the app reads the turn as answered.
    case unavailable
    /// Refused before the turn began: a 503 in the API's error envelope, with nothing stored, so
    /// the question can be sent again.
    case refused
    /// Ends on `done` moving the person to another thread (`/group create`, which files the new
    /// group's chat beside the thread), which home lists from then on in place of the old one.
    case rotate
    /// A command that opens a new topic in the personal thread (`/reset` there): the server writes
    /// a divider, the command's answer and the agent's welcome, and the person stays on the thread,
    /// as the live suite saw it do (LiveTests/WireContractTests.swift).
    case topic
    /// A command the server answers itself, with the buttons of a card under its words. The person's
    /// line is stored as they sent it. One that switches the agent names the `lead` that leads the
    /// thread from then on. Waits on `hold` before any frame.
    case command(String, buttons: [CommandButton], lead: String?, hold: Gate?)
}

/// A button of a command's card: what it shows, and the text a tap sends.
struct CommandButton: Sendable {
    let label: String
    let value: String
}

/// A personal thread on a scripted server.
///
/// ```swift
/// let pierre = ScriptedPierre(rows: ScriptedPierre.history(pairs: 12), turns: [.unavailable])
/// let server = try ScriptedServer(port: port, router: pierre.answer)
/// ```
final class ScriptedPierre: Sendable {
    /// The conversation the scripted thread is.
    static let conversationID = "c0a80000-0000-4000-8000-0000000000c1"
    /// The agent's name and the thread's title, as the server sends them.
    static let agentName = "Ultra-Trail Agent"
    /// The name the app gives the agent of the athlete's own thread, which this thread is: the
    /// product it speaks as, in the header, on every reply and in the composer prompt.
    static let productName = "Dravr"
    /// The thread's agent id, as the conversation and the replies it answered name it.
    static let agentID = "c0a80000-0000-4000-8000-0000000000b1"
    /// The thread a rotating turn moves the person to, and its title.
    static let rotatedConversationID = "c0a80000-0000-4000-8000-0000000000c2"
    static let rotatedTitle = "Fresh start"
    /// Answered on the stage frame every turn opens with.
    private static let stage = #"{"kind":"stage","id":"prompt_assembly","title":"prompt_assembly","status":"started"}"#
    private static let unavailableFrame =
        #"{"error":"The resource is temporarily unavailable","status":503,"code":"ResourceUnavailable"}"#
    /// The body of a 503 refused before a turn began: the API's error envelope (`ErrorResponse` of
    /// the platform's `pierre-core`), never the `failed` frame's, whose string `error` key reads as
    /// an OAuth refusal, which no retry answers.
    static let refusal =
        #"{"code":"ResourceUnavailable","message":"The resource is temporarily unavailable","#
        + #""request_id":"scripted-request","timestamp":"2026-11-29T08:00:00Z"}"#
    /// The reply the server files for a turn no model answered.
    static let apology =
        "I can't answer right now: the service I rely on to reply is briefly unavailable, and the team has been "
        + "notified. Your question is saved. Try again in a few minutes."
    private static let serviceUnavailable = 503
    /// Seconds between two rows of the scripted history.
    private static let rowSpacing: TimeInterval = 60

    /// A stored row of the thread.
    struct Row: Sendable {
        let id: String
        let role: String
        let content: String
        let createdAt: Date
        /// The row's `scene_blocks`: a JSON array of charts, tables and a plan, as text.
        var sceneBlocks: String?
        /// Why the reply ended; `stop` for an assistant row when `nil`.
        var finishReason: String?
        /// The labels of the buttons a welcome row offers.
        var actionLabels: [String] = []
        /// The channel of the turn that wrote the row; `nil` for a row no turn wrote (a welcome, a
        /// divider, the server's reply to a failed turn), which the server sends without one.
        var channelType: String? = "mobile"
        /// Whether the model turn that wrote the row called a tool that writes; `nil` for a row no
        /// model turn wrote, which the server sends without it.
        var turnAttemptedWrite: Bool?
        /// The agent that answered, as the server files it on every reply a model turn wrote;
        /// `nil` for any other row, which the server sends without `answered_by` or its title.
        var answeredBy: ScriptedPierre.AnsweringAgent?

        var json: [String: Any?] {
            var row: [String: Any?] = [
                "id": id, "role": role, "content": content, "token_count": nil, "channel_type": channelType,
                "scene_blocks": sceneBlocks, "created_at": ScriptedPierre.timestamp(createdAt),
                "finish_reason": finishReason ?? (role == "assistant" ? "stop" : nil),
                "actions": actionLabels.isEmpty ? nil : ScriptedPierre.actions(actionLabels),
                "turn_attempted_write": turnAttemptedWrite,
            ]
            if let answeredBy {
                row["answered_by"] = answeredBy.id
                row["answered_by_title"] = answeredBy.title
            }
            return row
        }
    }

    /// An agent that answers a turn, by its id and its title in the reader's locale.
    struct AnsweringAgent: Sendable {
        let id: String
        let title: String
    }

    /// The thread's own agent, which answers every scripted model turn.
    static let threadAgent = AnsweringAgent(id: agentID, title: agentName)

    private struct State {
        var rows: [Row]
        var turns: [TurnScript]
        var requests: [String] = []
        /// The content of every message sent, as the app posted it.
        var sent: [String] = []
        var serial = 0
        var rotated = false
        /// The title of the agent that leads the thread; `nil` when the server names none.
        var lead: String?
    }

    private let state: Mutex<State>
    private let issuer: String

    /// Creates the thread with its stored `rows`, oldest first, and the scripts of the turns
    /// that will be sent to it, in order. `lead` is the title of the agent that leads it. `issuer` is
    /// the base URL the app was built against.
    init(rows: [Row], turns: [TurnScript], lead: String? = ScriptedPierre.agentName, issuer: String) {
        state = Mutex(State(rows: rows, turns: turns, lead: lead))
        self.issuer = issuer
    }

    /// `pairs` questions and their one-line answers, oldest first, a minute apart and ending an
    /// hour ago, so they read as one day of the thread.
    static func history(pairs: Int, now: Date = .now) -> [Row] {
        let start = now.addingTimeInterval(-TimeInterval(pairs * 2) * rowSpacing - 3_600)
        return (0..<pairs).flatMap { index -> [Row] in
            let asked = start.addingTimeInterval(TimeInterval(index * 2) * rowSpacing)
            return [
                Row(id: "history-q\(index)", role: "user", content: "Question \(index)", createdAt: asked),
                Row(
                    id: "history-a\(index)", role: "assistant", content: "Answer \(index).",
                    createdAt: asked.addingTimeInterval(rowSpacing), turnAttemptedWrite: false,
                    answeredBy: threadAgent),
            ]
        }
    }

    /// The paths of every request so far, in order, with their method: `POST /api/...`.
    var requests: [String] {
        state.withLock { $0.requests }
    }

    /// The content of every message sent so far, in order, as the app posted it: a starter's
    /// postback, not the label its row shows.
    var sent: [String] {
        state.withLock { $0.sent }
    }

    /// Answers one request: the session's routes, then the thread's and the starters an empty one
    /// is offered, then the plan behind the Today strip. Anything else is not scripted and answers 404.
    @Sendable func answer(_ request: ServedRequest) async -> ServedResponse {
        state.withLock { $0.requests.append("\(request.method) \(request.path)") }
        return ScriptedSignIn.answer(request, issuer: issuer, prefix: "ui-test", user: Self.user) ?? thread(request)
            ?? Self.starters(request) ?? plan(request)
            ?? json(["error": "not scripted", "code": "ResourceNotFound"], status: 404)
    }

    private func thread(_ request: ServedRequest) -> ServedResponse? {
        let conversation = "/api/chat/conversations/\(Self.conversationID)"
        let rotated = "/api/chat/conversations/\(Self.rotatedConversationID)"
        let isRotated = state.withLock { $0.rotated }
        let lead = state.withLock { $0.lead }
        var current = isRotated ? Self.rotatedConversation : Self.conversation
        current["agent_title"] = lead
        switch (request.method, request.path) {
        case ("GET", "/api/groups/mine"):
            // A person in no group: home opens no room.
            return json(["groups": [Any?]()])
        case ("GET", "/api/chat/conversations"):
            var row = current
            // The rotated thread is empty: it has no last message to preview.
            row["last_message"] = isRotated ? nil : state.withLock { $0.rows.last }.map(Self.lastMessage)
            return json(["conversations": [row], "total": 1])
        case ("GET", "/api/chat/personal"):
            return json(["conversation": Self.personal(current), "agent_title": lead])
        case ("GET", rotated + "/messages"):
            return json(["messages": [Any?](), "feedback": [Any?](), "has_more": false, "awaiting_reply": nil])
        case ("POST", rotated + "/read"):
            return .noContent
        case ("GET", conversation + "/messages"):
            let rows = state.withLock { $0.rows }.map(\.json)
            return json(["messages": rows, "feedback": [Any?](), "has_more": false, "awaiting_reply": nil])
        case ("POST", conversation + "/messages"), ("POST", rotated + "/messages"):
            let content = request.json["content"] as? String ?? ""
            state.withLock { $0.sent.append(content) }
            return turn(question: Self.question(content))
        case ("POST", conversation + "/stop"):
            return json(["stopped": true])
        case ("POST", conversation + "/read"):
            return .noContent
        default:
            return nil
        }
    }

    /// No plan: the strip has something to say, and the thread is what is under test.
    private func plan(_ request: ServedRequest) -> ServedResponse? {
        let today = Self.civil(.now)
        switch (request.method, request.path) {
        case ("GET", "/api/me/training-plan"):
            return json(["plan": nil, "today": today])
        case ("GET", "/api/me/calendar"):
            return json([
                "today": today, "time_zone": "UTC", "from": request.query["from"] ?? today,
                "to": request.query["to"] ?? today, "history_start": today, "activities": [Any?](),
            ])
        default:
            return nil
        }
    }

    /// The hosted page answers at once: it sends the person back with a code for the `state`
    /// the app sent, from the issuer the app expects.
    private func turn(question: String) -> ServedResponse {
        let next: (script: TurnScript, serial: Int)? = state.withLock { state in
            guard !state.turns.isEmpty else {
                return nil
            }
            state.serial += 1
            return (state.turns.removeFirst(), state.serial)
        }
        guard let next else {
            return json(["error": "no turn scripted", "code": "ResourceUnavailable"], status: 503)
        }
        switch next.script {
        case .unavailable:
            let now = Date.now
            let asked = Row(id: "turn-q\(next.serial)", role: "user", content: question, createdAt: now)
            let apology = Row(
                id: "turn-a\(next.serial)", role: "assistant", content: Self.apology, createdAt: now,
                finishReason: "interrupted", channelType: nil)
            state.withLock { $0.rows += [asked, apology] }
            return .eventStream([.frame(event: "failed", data: Self.unavailableFrame)])
        case .refused:
            return .json(Self.serviceUnavailable, Data(Self.refusal.utf8))
        case .rotate:
            var envelope = store(question: question, reply: "New thread.", serial: next.serial, command: true)
            state.withLock { $0.rotated = true }
            envelope["rotated_to_conversation_id"] = Self.rotatedConversationID
            return .eventStream([
                .frame(event: "block", data: Self.encode(Self.prose("New thread."))),
                .frame(event: "done", data: Self.encode(envelope)),
            ])
        case .topic:
            return openTopic(question: question, serial: next.serial)
        case .command(let answer, let buttons, let lead, let hold):
            return command(
                store(question: question, reply: answer, serial: next.serial, command: true),
                blocks: [Self.prose(answer)] + (buttons.isEmpty ? [] : [Self.card(buttons)]), lead: lead, hold: hold)
        case .reply(let reply, let hold, let slices, let pace):
            var steps: [StreamStep] = hold.map { [.gate($0)] } ?? []
            steps.append(.frame(event: "progress", data: Self.stage))
            for slice in Self.slices(of: reply, count: slices) {
                steps.append(.pause(pace))
                steps.append(.frame(event: "delta", data: Self.encode(["delta": slice])))
            }
            // The finished reply's blocks, then the envelope, as the server streams a model turn.
            steps.append(.frame(event: "block", data: Self.encode(Self.prose(reply))))
            steps.append(
                .frame(event: "done", data: Self.encode(store(question: question, reply: reply, serial: next.serial))))
            return .eventStream(steps)
        }
    }

    /// Stores the turn's question and reply and returns its `done` envelope. A command's rows end
    /// on `command`, a model's reply on `stop`.
    private func store(question: String, reply: String, serial: Int, command: Bool = false) -> [String: Any?] {
        let now = Date.now
        let finish = command ? Self.commandFinish : nil
        let asked = Row(id: "turn-q\(serial)", role: "user", content: question, createdAt: now, finishReason: finish)
        let answered = Row(
            id: "turn-a\(serial)", role: "assistant", content: reply, createdAt: now, finishReason: finish,
            turnAttemptedWrite: command ? nil : false, answeredBy: command ? nil : Self.threadAgent)
        state.withLock { $0.rows += [asked, answered] }
        return [
            "turn_id": "turn-\(serial)", "user_message": asked.json,
            "assistant": [
                "message": answered.json, "blocks": [Self.prose(reply)], "finish_reason": finish ?? "STOP",
            ] as [String: Any?],
            "conversation_updated_at": Self.timestamp(now),
            "telemetry": [
                "model": "scripted", "provider_name": "scripted", "tool_calls_count": 0, "tools_called": [Any?](),
                "tool_steps": [Any?](), "execution_time_ms": 1,
            ] as [String: Any?],
        ]
    }

    /// The stream of a command's answer laid out as `blocks`; `lead` leads the thread from then on.
    private func command(
        _ stored: [String: Any?], blocks: [[String: Any?]], lead: String?, hold: Gate?
    ) -> ServedResponse {
        var envelope = stored
        if var assistant = envelope["assistant"] as? [String: Any?] {
            assistant["blocks"] = blocks
            envelope["assistant"] = assistant
        }
        if let lead {
            state.withLock { $0.lead = lead }
        }
        return .eventStream(
            (hold.map { [.gate($0)] } ?? []) + blocks.map { .frame(event: "block", data: Self.encode($0)) }
                + [.frame(event: "done", data: Self.encode(envelope))])
    }

    /// `/reset` in the personal thread: the divider, the command's rows and the welcome, in that
    /// order, and the stream that tells the app where the topic starts.
    private func openTopic(question: String, serial: Int) -> ServedResponse {
        let divider = Row(
            id: "topic-\(serial)", role: "system", content: "", createdAt: .now, finishReason: "divider",
            channelType: nil)
        state.withLock { $0.rows.append(divider) }
        var envelope = store(question: question, reply: Self.topicAnswer, serial: serial, command: true)
        let welcome = Row(
            id: "welcome-\(serial)", role: "assistant", content: Self.welcome, createdAt: .now,
            finishReason: "agent_welcome", actionLabels: Self.welcomeQuestions, channelType: nil)
        state.withLock { $0.rows.append(welcome) }
        envelope["opened_topic_divider_id"] = divider.id
        envelope["welcome_message"] = welcome.json
        return .eventStream([
            .frame(event: "block", data: Self.encode(Self.prose(Self.topicAnswer))),
            .frame(event: "done", data: Self.encode(envelope)),
        ])
    }

    private func json(_ object: [String: Any?], status: Int = 200) -> ServedResponse {
        .json(status, Data(Self.encode(object).utf8))
    }
}
