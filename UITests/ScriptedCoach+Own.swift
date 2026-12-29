// ABOUTME: The scripted coach's own side: their thread with the morning brief, and the Today of a coach who trains.
// ABOUTME: As the server does, the thread is listed once it is theirs, and a coach with none gets one only from the route that opens it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

extension ScriptedCoach {
    /// Whether the coach holds a thread of their own when the app signs them in.
    enum OwnThread: Sendable {
        /// It is listed beside their athletes' rooms.
        case listed
        /// They have none until the app opens one.
        case none
    }

    static let ownThreadID = "e3a7c9d2-2222-4c55-9a00-00000000b0c0"
    /// The brief's opening words, and the question the coach asked about their own training.
    static let briefText = "Good morning Marc. Inès reported strong pain, and Léa's Thursday waits on you."
    static let ownQuestion = "And my own long run on Sunday?"

    /// What the agent says in a thread the app just opened.
    static let welcomeText = "Hi Marc, this is your own thread with me."

    /// The rows of a thread the app opens for a coach who had none: the agent's welcome.
    static var openedRows: [ScriptedPierre.Row] {
        [
            ScriptedPierre.Row(
                id: "c0e10000-0000-4000-8000-0000000000c0", role: "assistant", content: welcomeText,
                createdAt: .now, channelType: nil)
        ]
    }

    /// The thread's rows: the morning brief, ending as the server ends it with a link per athlete to
    /// handle (`appendix`, `morning_brief.rs`), then the coach's own question. Maude stopped sharing
    /// since the brief was written.
    static func ownRows(issuer: String) -> [ScriptedPierre.Row] {
        let links = [(name: "Inès", id: inesID), (name: "Léa", id: leaID), (name: "Maude", id: maudeID)]
            .map { "- [\($0.name)](\(issuer)/#home/athlete/\($0.id))" }
        return [
            ScriptedPierre.Row(
                id: "c0e10000-0000-4000-8000-0000000000c1", role: "assistant",
                content: ([briefText, "", "Open in To handle:"] + links).joined(separator: "\n"),
                createdAt: todayAt(7, 0), turnAttemptedWrite: false),
            ScriptedPierre.Row(
                id: "c0e10000-0000-4000-8000-0000000000c2", role: "user", content: ownQuestion,
                createdAt: todayAt(7, 5)),
        ]
    }

    /// The thread's row in the conversation list.
    static var ownThreadRow: [String: Any?] {
        [
            "id": ownThreadID, "title": "Dravr", "model": "scripted", "message_count": 2, "total_tokens": 0,
            "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "agent_handle": nil, "agent_title": agentName,
            "group_id": nil, "group_name": nil, "channel_type": "mobile", "archived_at": nil, "personal": true,
            "subject_user_id": nil, "subject_group_id": nil, "subject_display_name": nil, "solo_athlete": nil,
            "plan_thread": false, "unread_count": 1, "last_message": nil, "created_at": "2026-11-01T08:00:00Z",
            "updated_at": ScriptedPierre.timestamp(todayAt(7, 5)),
        ]
    }

    /// The thread as the routes that resolve or open it answer it.
    private static var ownThread: [String: Any?] {
        [
            "id": ownThreadID, "title": "Dravr", "model": "scripted",
            "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "group_id": nil, "total_tokens": 0,
            "created_at": "2026-11-01T08:00:00Z", "updated_at": "2026-11-01T08:00:00Z", "personal": true,
            "subject_user_id": nil, "subject_group_id": nil, "subject_display_name": nil,
        ]
    }

    /// The words that create a group, the group's name and its room.
    static let createGroup = "/group create Sunday"
    static let createdGroupName = "Sunday"
    private static let createdGroupID = "e3a7c9d2-1111-4c55-9a00-00000000a0c0"
    private static let createdRoomID = "e3a7c9d2-2222-4c55-9a00-00000000b0c1"

    /// The reply that creates a group, held until ``groupReply`` opens: its last event names the
    /// group's room, which the app then opens, and which the list holds from then on.
    func createsGroup(envelope: inout [String: Any?]) -> ServedResponse {
        envelope["rotated_to_conversation_id"] = Self.createdRoomID
        state.withLock { $0.rows[Self.createdRoomID] = [] }
        return .eventStream([
            .frame(event: "delta", data: ScriptedPierre.encode(["delta": Self.answer])),
            .gate(groupReply),
            .frame(event: "done", data: ScriptedPierre.encode(envelope)),
        ])
    }

    /// The created group's room as the list holds it.
    private static var createdRoomRow: [String: Any?] {
        var row = leaRoomRow
        row["id"] = createdRoomID
        row["title"] = createdGroupName
        row["group_id"] = createdGroupID
        row["group_name"] = createdGroupName
        row["solo_athlete"] = nil as Any?
        return row
    }

    /// The created group's own reads: nobody has joined it and nothing is written there.
    private func createdGroup(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/groups/\(Self.createdGroupID)"):
            var group = Self.leaGroup
            group["id"] = Self.createdGroupID
            group["name"] = Self.createdGroupName
            group["solo_athlete"] = nil as Any?
            return json(group)
        case ("GET", "/api/chat/groups/\(Self.createdGroupID)/transcript"):
            return json(["group_id": Self.createdGroupID, "members": [Any?](), "entries": [Any?]()])
        default:
            return nil
        }
    }

    /// Whether the app read the coach's own thread in a way that marks it read, as the server does on
    /// a read of the newest rows without `peek` and on a move of the read marker.
    var readTheirOwnThread: Bool {
        state.withLock { state in
            state.requests.contains { request in
                switch (request.method, request.path) {
                case ("GET", "/api/chat/conversations/\(Self.ownThreadID)/messages"):
                    request.query["before"] == nil && request.query["peek"] != "true"
                case ("POST", "/api/chat/conversations/\(Self.ownThreadID)/read"): true
                default: false
                }
            }
        }
    }

    /// Whether the coach holds a thread of their own by now.
    private var hasOwnThread: Bool {
        state.withLock { $0.rows[Self.ownThreadID] != nil }
    }

    /// The routes of the coach's own side.
    func own(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/chat/conversations"):
            // An account that coaches no group holds no athlete's room: its own thread is all it has.
            let coaches = state.withLock { $0.access == .coach }
            let rows =
                (hasOwnThread ? [Self.ownThreadRow] : []) + (coaches ? [Self.leaRoomRow, Self.leaWorkThreadRow] : [])
                + (state.withLock { $0.rows[Self.createdRoomID] != nil } ? [Self.createdRoomRow] : [])
            return json(["conversations": rows, "total": rows.count])
        case ("GET", "/api/chat/personal"):
            let holds = hasOwnThread
            return json(["conversation": holds ? Self.ownThread : nil, "agent_title": holds ? Self.agentName : nil])
        case ("POST", "/api/chat/personal/topics"):
            state.withLock { $0.rows[Self.ownThreadID] = Self.openedRows }
            return .json(201, Data(ScriptedPierre.encode(["conversation": Self.ownThread, "divider": nil]).utf8))
        case ("GET", ScriptedToday.path):
            return ScriptedToday.answer(ScriptedToday.sunday(hasPlan: true), to: request)
        case ("GET", "/api/me/training-plan"):
            return .json(200, Recorded.data("training-plan"))
        case ("GET", "/api/me/calendar"):
            return .json(200, Recorded.data("calendar"))
        default:
            return createdGroup(request)
        }
    }
}
