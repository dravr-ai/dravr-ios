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
    /// Ends on a `failed` frame the server answers when no model is reachable; nothing is stored,
    /// so the question can be sent again.
    case unavailable
    /// Ends on `done` moving the person to a new personal thread (`/reset`), which home lists from
    /// then on in place of the old one; the turn's rows are filed in the new thread.
    case rotate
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
    /// The agent's name, the thread's title and the name the composer prompt carries.
    static let agentName = "Ultra-Trail Agent"
    /// The thread a rotating turn moves the person to, and its title.
    static let rotatedConversationID = "c0a80000-0000-4000-8000-0000000000c2"
    static let rotatedTitle = "Fresh start"
    /// Answered on the stage frame every turn opens with.
    private static let stage = #"{"kind":"stage","id":"prompt_assembly","title":"prompt_assembly","status":"started"}"#
    private static let unavailableFrame =
        #"{"error":"The resource is temporarily unavailable","status":503,"code":"ResourceUnavailable"}"#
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

        fileprivate var json: [String: Any?] {
            [
                "id": id, "role": role, "content": content, "token_count": nil, "channel_type": "mobile",
                "scene_blocks": sceneBlocks, "created_at": ScriptedPierre.timestamp(createdAt),
            ]
        }
    }

    private struct State {
        var rows: [Row]
        var turns: [TurnScript]
        var requests: [String] = []
        var serial = 0
        var rotated = false
    }

    private let state: Mutex<State>
    private let issuer: String

    /// Creates the thread with its stored `rows`, oldest first, and the scripts of the turns
    /// that will be sent to it, in order. `issuer` is the base URL the app was built against.
    init(rows: [Row], turns: [TurnScript], issuer: String) {
        state = Mutex(State(rows: rows, turns: turns))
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
                    createdAt: asked.addingTimeInterval(rowSpacing)),
            ]
        }
    }

    /// The paths of every request so far, in order, with their method: `POST /api/...`.
    var requests: [String] {
        state.withLock { $0.requests }
    }

    /// Answers one request: the session's routes, then the thread's, then the plan behind the
    /// Today strip. Anything else is not scripted and answers 404.
    @Sendable func answer(_ request: ServedRequest) async -> ServedResponse {
        state.withLock { $0.requests.append("\(request.method) \(request.path)") }
        return session(request) ?? thread(request) ?? plan(request)
            ?? json(["error": "not scripted", "code": "ResourceNotFound"], status: 404)
    }

    private func session(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/oauth2/authorize"): authorize(request)
        case ("POST", "/oauth/token"): json(Self.tokens)
        case ("GET", "/api/auth/session"): json(["user": Self.user, "access_token": Self.accessToken])
        case ("POST", "/api/auth/logout"): .noContent
        default: nil
        }
    }

    private func thread(_ request: ServedRequest) -> ServedResponse? {
        let conversation = "/api/chat/conversations/\(Self.conversationID)"
        let rotated = "/api/chat/conversations/\(Self.rotatedConversationID)"
        let current = state.withLock { $0.rotated } ? Self.rotatedConversation : Self.conversation
        switch (request.method, request.path) {
        case ("GET", "/api/chat/conversations"):
            return json(["conversations": [current], "total": 1])
        case ("GET", "/api/chat/personal"):
            return json(["conversation": current])
        case ("GET", rotated + "/messages"):
            return json(["messages": [Any?](), "feedback": [Any?](), "has_more": false, "awaiting_reply": nil])
        case ("POST", rotated + "/read"):
            return .noContent
        case ("GET", conversation + "/messages"):
            let rows = state.withLock { $0.rows }.map(\.json)
            return json(["messages": rows, "feedback": [Any?](), "has_more": false, "awaiting_reply": nil])
        case ("POST", conversation + "/messages"):
            return turn(question: request.json["content"] as? String ?? "")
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
    private func authorize(_ request: ServedRequest) -> ServedResponse {
        var callback = URLComponents(string: "dravr://auth/callback")
        callback?.queryItems = [
            URLQueryItem(name: "code", value: "ui-test-code"),
            URLQueryItem(name: "state", value: request.query["state"]),
            URLQueryItem(name: "iss", value: issuer),
        ]
        return .redirect(callback?.string ?? "")
    }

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
            return .eventStream([.frame(event: "failed", data: Self.unavailableFrame)])
        case .rotate:
            var envelope = store(question: question, reply: "New thread.", serial: next.serial)
            state.withLock { $0.rotated = true }
            envelope["rotated_to_conversation_id"] = Self.rotatedConversationID
            return .eventStream([.frame(event: "done", data: Self.encode(envelope))])
        case .reply(let reply, let hold, let slices, let pace):
            var steps: [StreamStep] = hold.map { [.gate($0)] } ?? []
            steps.append(.frame(event: "progress", data: Self.stage))
            for slice in Self.slices(of: reply, count: slices) {
                steps.append(.pause(pace))
                steps.append(.frame(event: "delta", data: Self.encode(["delta": slice])))
            }
            steps.append(
                .frame(event: "done", data: Self.encode(store(question: question, reply: reply, serial: next.serial))))
            return .eventStream(steps)
        }
    }

    /// Stores the turn's question and reply and returns its `done` envelope.
    private func store(question: String, reply: String, serial: Int) -> [String: Any?] {
        let now = Date.now
        let asked = Row(id: "turn-q\(serial)", role: "user", content: question, createdAt: now)
        let answered = Row(id: "turn-a\(serial)", role: "assistant", content: reply, createdAt: now)
        state.withLock { $0.rows += [asked, answered] }
        return [
            "turn_id": "turn-\(serial)", "user_message": asked.json,
            "assistant": [
                "message": answered.json, "blocks": [["type": "prose", "text": reply]], "finish_reason": "STOP",
            ] as [String: Any?],
            "conversation_updated_at": Self.timestamp(now),
            "telemetry": [
                "model": "scripted", "provider_name": "scripted", "tool_calls_count": 0, "tools_called": [Any?](),
                "execution_time_ms": 1,
            ] as [String: Any?],
        ]
    }

    private func json(_ object: [String: Any?], status: Int = 200) -> ServedResponse {
        .json(status, Data(Self.encode(object).utf8))
    }
}

// MARK: - Wire bodies

extension ScriptedPierre {
    fileprivate static let accessToken = "ui-test-access"

    fileprivate static var user: [String: Any?] {
        [
            "id": "c0a80000-0000-4000-8000-0000000000a1", "user_id": "c0a80000-0000-4000-8000-0000000000a1",
            "email": "athlete@example.invalid", "display_name": "Test Athlete", "is_admin": false, "role": "user",
            "user_status": "active", "tenant_id": "c0a80000-0000-4000-8000-0000000000e1", "email_verified": true,
            "activation": "active", "created_at": "2026-11-01T08:00:00Z", "locale": "en",
            "coaching_persona": "casual", "manages_roster": false, "analytics_consent": false,
            "analytics_consent_answered": true,
        ]
    }

    fileprivate static var tokens: [String: Any?] {
        [
            "access_token": accessToken, "token_type": "Bearer", "expires_in": 3_600,
            "refresh_token": "ui-test-refresh", "scope": "offline_access", "user": user,
        ]
    }

    fileprivate static var conversation: [String: Any?] {
        [
            "id": conversationID, "title": agentName, "model": "scripted", "message_count": 0, "total_tokens": 0,
            "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "agent_handle": nil, "agent_title": agentName,
            "group_id": nil, "group_name": nil, "channel_type": "mobile", "archived_at": nil, "personal": true,
            "subject_user_id": nil, "subject_group_id": nil, "subject_display_name": nil, "unread_count": 0,
            "created_at": "2026-11-01T08:00:00Z", "updated_at": timestamp(.now),
        ]
    }

    /// The thread a rotating turn moves the person to: personal, empty, newer than the first.
    fileprivate static var rotatedConversation: [String: Any?] {
        var row = conversation
        row["id"] = rotatedConversationID
        row["title"] = rotatedTitle
        return row
    }

    /// `text` cut into `count` pieces of about equal length; the pieces join back into `text`.
    fileprivate static func slices(of text: String, count: Int) -> [String] {
        let characters = Array(text)
        let size = max(1, (characters.count + count - 1) / max(count, 1))
        return stride(from: 0, to: characters.count, by: size).map {
            String(characters[$0..<min($0 + size, characters.count)])
        }
    }

    fileprivate static func timestamp(_ date: Date) -> String {
        date.formatted(.iso8601)
    }

    fileprivate static func civil(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day())
    }

    /// A JSON document of `object`, with `nil` written as `null`. Every value the script writes is
    /// a string, a number, a Boolean, `nil` or a collection of them, which always serialises.
    fileprivate static func encode(_ object: [String: Any?]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: nulled(object), options: [.sortedKeys])) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func nulled(_ value: Any?) -> Any {
        switch value {
        case nil: NSNull()
        case let object as [String: Any?]: object.mapValues(nulled)
        case let array as [Any?]: array.map(nulled)
        case let some?: some
        }
    }
}
