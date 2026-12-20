// ABOUTME: The scripted athlete's bodies: the recorded token, user and refusals, and the rows of home's list.
// ABOUTME: Each is a live server's recording with only the scripted name, ids, unread counts and dates changed.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

// MARK: - Recorded bodies

extension ScriptedAthlete {
    static let accessToken = "scripted-access"
    static let refreshToken = "scripted-refresh"
    /// The live server's refusal of a refresh token it no longer honours (the live suite's capture).
    static let invalidGrant = #"{"error":"invalid_grant","error_description":"Invalid or expired refresh token"}"#
    /// The token endpoint's refusal of a suspended account's refresh, naming its state as `reason`
    /// (`crates/pierre-routes-auth/src/token_errors.rs`, `grant_error_response`).
    static let suspendedRefusal =
        #"{"error":"access_denied","error_description":"Account refused","reason":"account_suspended"}"#
    /// The 403 of an account that is not let in, in the envelope the pending capture shows, with the
    /// server's `AccountSuspended` code and message (`crates/pierre-core/src/errors/mod.rs`).
    static var suspendedBody: Data {
        var body = Recorded.object("session-pending-403")
        body["code"] = "AccountSuspended"
        body["message"] = "Account has been suspended"
        return Recorded.encode(body)
    }
    /// A 503 in the server's error envelope, with the code and message a down store answers.
    static var unavailableBody: Data {
        var body = Recorded.object("session-pending-403")
        body["code"] = "ResourceUnavailable"
        body["message"] = "The resource is temporarily unavailable"
        return Recorded.encode(body)
    }

    static let personalID = "e9a9701c-8479-4b28-ba1c-c319e996214f"
    static let openedRoomID = "de19f551-e5a0-4ad2-8786-83ed4beeaafd"
    static let openedRoomGroupID = "e7eafbe0-daf2-5cda-bc43-55e8fd75afeb"
    static let otherRoomID = "40cb5428-1e49-4a1c-b8f8-8c5958f4a51b"
    /// The athlete's room in the coached group, whichever way it was filed.
    static let coachedRoomID = "5d6e2f40-6b1a-4c3e-9f0a-3a8c2b1d7e01"

    /// The recorded user with the scripted name and email, in `status`.
    static func user(status: String) -> [String: Any] {
        var user = (Recorded.object("session-active")["user"] as? [String: Any]) ?? [:]
        user["display_name"] = displayName
        user["email"] = email
        user["manages_roster"] = false
        user["user_status"] = status
        user["activation"] = status == "pending" ? "review" : "active"
        return user
    }

    /// The recorded token response of a pending account, for an account in `standing`.
    func tokens(_ standing: Standing) -> [String: Any] {
        var body = Recorded.object("token-response-pending")
        body["access_token"] = Self.accessToken
        body["refresh_token"] = Self.refreshToken
        body["user"] = Self.user(for: standing)
        return body
    }

    /// A row of the athlete's recorded rooms list with the unread count the test holds.
    func row(_ capture: String, id: String, _ current: State, updatedAt: String) -> [String: Any] {
        let rows = Recorded.object(capture)["conversations"] as? [[String: Any]] ?? []
        var row = rows.first { $0["id"] as? String == id } ?? [:]
        row["unread_count"] = current.unread[id] ?? 0
        row["updated_at"] = updatedAt
        // The capture predates `plan_thread`, which the list now sends on every row; none of the
        // athlete's rows is a coach's plan thread.
        row["plan_thread"] = row["plan_thread"] ?? false
        return row
    }

    /// The personal thread, the newest row.
    func personalRow(_ current: State) -> [String: Any] {
        row("athlete.rooms-list-after", id: Self.personalID, current, updatedAt: "2026-11-28T10:05:00+00:00")
    }

    /// The group room the tests open, second: its last message is the coach's correction.
    func openedRoomRow(_ current: State) -> [String: Any] {
        var room = row("coach.rooms-list-after", id: Self.openedRoomID, current, updatedAt: "2026-11-28T10:00:00+00:00")
        room["last_message"] = [
            "preview": Self.correction, "role": "assistant", "created_at": "2026-11-28T10:00:00+00:00",
        ]
        return room
    }

    /// The athlete's room in the coached group `GET /api/groups/mine` lists: the quiet room's
    /// recorded row under the coached group's id and name, archived or live.
    func coachedRoomRow(_ current: State, archived: Bool) -> [String: Any] {
        var room = row(
            "athlete.rooms-list-after", id: Self.otherRoomID, current, updatedAt: "2026-11-28T09:50:00+00:00")
        room["id"] = Self.coachedRoomID
        room["title"] = Self.coachedGroupName
        room["group_id"] = Self.coachedGroupID
        room["group_name"] = Self.coachedGroupName
        room["unread_count"] = 0
        room["archived_at"] = archived ? "2026-11-28T09:55:00+00:00" as Any : NSNull()
        return room
    }

    /// The coached room as `POST /api/chat/groups/{id}/room` answers it: the recorded room opened
    /// for a member, under the coached group's id and name.
    static func coachedRoom() -> [String: Any] {
        var room = Recorded.object("athlete.group-room")
        room["id"] = coachedRoomID
        room["title"] = coachedGroupName
        room["group_id"] = coachedGroupID
        return room
    }

    /// A quiet group room, the oldest row, with nothing said in it yet.
    func otherRoomRow(_ current: State) -> [String: Any] {
        row("athlete.rooms-list-after", id: Self.otherRoomID, current, updatedAt: "2026-11-28T09:57:43+00:00")
    }

    /// The group's recorded transcript, then the coach's correction of the athlete's own reply.
    static func openedRoomTranscript() -> [String: Any] {
        var transcript = Recorded.object("coach.group-transcript-after-send")
        var entries = transcript["entries"] as? [[String: Any]] ?? []
        guard let reply = entries.last(where: { $0["own"] as? Bool == true && $0["speaker"] as? String == "coach" })
        else {
            return transcript
        }
        entries.append([
            "id": "c0a80000-0000-4000-8000-00000000c0e1", "speaker": "correction", "withheld": false, "own": true,
            "author_user_id": reply["author_user_id"] ?? NSNull(),
            "author_display_name": reply["author_display_name"] ?? NSNull(),
            "content": correction, "message_id": NSNull(),
            "corrects": [
                "entry_id": reply["id"] ?? "", "message_id": reply["message_id"] ?? NSNull(),
                "excerpt": reply["content"] ?? "",
            ],
            "corrector": ["user_id": "81114cf4-34b0-4f66-96ad-349720a05f12", "display_name": "Coach Home"],
            "created_at": "2026-11-28T10:00:00+00:00",
        ])
        transcript["entries"] = entries
        return transcript
    }
}
