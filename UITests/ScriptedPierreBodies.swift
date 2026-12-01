// ABOUTME: The bodies ScriptedPierre serves, in the shapes the live server answers them: the user, tokens, threads, rows.
// ABOUTME: Held to those shapes by the wire contract (LiveTests/WireContractTests.swift), which compares them with a real stack.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedPierre {
    static let accessToken = "ui-test-access"
    static let csrfToken = "ui-test-csrf"

    static var user: [String: Any?] {
        [
            "id": "c0a80000-0000-4000-8000-0000000000a1", "user_id": "c0a80000-0000-4000-8000-0000000000a1",
            "email": "athlete@example.invalid", "display_name": "Test Athlete", "is_admin": false, "role": "user",
            "user_status": "active", "tenant_id": "c0a80000-0000-4000-8000-0000000000e1", "email_verified": true,
            "activation": "active", "created_at": "2026-11-01T08:00:00Z", "locale": "en",
            "coaching_persona": "casual", "manages_roster": false, "analytics_consent": false,
            "analytics_consent_answered": true,
        ]
    }

    static var tokens: [String: Any?] {
        [
            "access_token": accessToken, "token_type": "Bearer", "expires_in": 3_600,
            "refresh_token": "ui-test-refresh", "scope": "offline_access", "user": user, "csrf_token": csrfToken,
        ]
    }

    static var conversation: [String: Any?] {
        [
            "id": conversationID, "title": agentName, "model": "scripted", "message_count": 0, "total_tokens": 0,
            "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "agent_handle": nil, "agent_title": agentName,
            "group_id": nil, "group_name": nil, "channel_type": "mobile", "archived_at": nil, "personal": true,
            "plan_thread": false, "subject_user_id": nil, "subject_group_id": nil, "subject_display_name": nil,
            "unread_count": 0,
            "created_at": "2026-11-01T08:00:00Z", "updated_at": timestamp(.now),
        ]
    }

    static let commandFinish = "command"
    static let topicAnswer = "New conversation started — fresh slate."
    static let welcome = "Hi! Your agent here."
    static let welcomeQuestions = ["Meet my team", "What can you see?"]

    /// A prose block, as a reply's `blocks` and a `block` frame carry it.
    static func prose(_ text: String) -> [String: Any?] {
        ["type": "prose", "text": text]
    }

    /// The link a scripted reconnect block carries, on a host that resolves nowhere.
    static let reconnectLink = "https://app.example.invalid/r/scripted"

    /// A reconnect block for Garmin, as a reply's `blocks` and a `block` frame carry it.
    static func reconnect(text: String) -> [String: Any?] {
        [
            "type": "reconnect", "provider": "sciotte_garmin", "display_name": "Garmin", "url": reconnectLink,
            "text": text,
        ]
    }

    /// A welcome's `actions`: its title and one postback button per label.
    static func actions(_ labels: [String]) -> [String: Any?] {
        [
            "title": "To get started, you can ask me:",
            "actions": labels.enumerated().map { index, label -> [String: Any?] in
                ["label": label, "action_type": "postback", "value": "uc:\(index):\(label)"]
            },
        ]
    }

    /// A list row's `last_message`: the newest row's opening words, who wrote it and when.
    static func lastMessage(_ row: Row) -> [String: Any?] {
        [
            "preview": String(row.content.prefix(previewLength)), "role": row.role,
            "created_at": timestamp(row.createdAt),
        ]
    }

    /// The characters of a list row's preview.
    private static let previewLength = 120

    /// The thread as `GET /api/chat/personal` answers it: the conversation without the list's own
    /// fields (the agent's handle and title, the group's name, the channel, the counts).
    static func personal(_ row: [String: Any?]) -> [String: Any?] {
        row.filter { !listOnlyFields.contains($0.key) }
    }

    private static let listOnlyFields: Set<String> = [
        "agent_handle", "agent_title", "group_name", "channel_type", "archived_at", "message_count",
        "unread_count", "last_message",
    ]

    /// The thread a rotating turn moves the person to: personal, empty, newer than the first.
    static var rotatedConversation: [String: Any?] {
        var row = conversation
        row["id"] = rotatedConversationID
        row["title"] = rotatedTitle
        return row
    }

    /// `text` cut into `count` pieces of about equal length; the pieces join back into `text`.
    static func slices(of text: String, count: Int) -> [String] {
        let characters = Array(text)
        let size = max(1, (characters.count + count - 1) / max(count, 1))
        return stride(from: 0, to: characters.count, by: size).map {
            String(characters[$0..<min($0 + size, characters.count)])
        }
    }

    static func timestamp(_ date: Date) -> String {
        date.formatted(.iso8601)
    }

    static func civil(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day())
    }

    /// A JSON document of `object`, with `nil` written as `null`. Every value the script writes is
    /// a string, a number, a Boolean, `nil` or a collection of them, which always serialises.
    static func encode(_ object: [String: Any?]) -> String {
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
