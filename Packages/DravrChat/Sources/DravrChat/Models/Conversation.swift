// ABOUTME: A conversation as the server lists and opens it: a group room, a coach's subject thread or a direct thread.
// ABOUTME: Mirrors ConversationSummaryResponse and ConversationResponse of the server's chat routes, field for field.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// What a conversation is, by the precedence both other clients read a row with.
///
/// A group room is not one shared conversation: each member holds their own conversation bound
/// to the group, and the thread on screen is composed from it and the room's transcript
/// (``RoomThread``). The server has no "list my groups" route, so the rooms a person is in are
/// the rows of the conversation list whose kind is ``room(groupID:)``.
public enum ConversationKind: Equatable, Sendable {
    /// The caller's conversation in a group's room.
    case room(groupID: String)
    /// A human coach's thread about one athlete of a group they coach.
    case subject(athleteUserID: String)
    /// A thread between the caller and an agent alone.
    case direct
}

/// The one athlete of a room, named to the group's human coach only.
public struct SoloAthlete: Decodable, Equatable, Sendable {
    /// The athlete's user id.
    public let userID: String
    /// The athlete's roster name.
    public let displayName: String

    private enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
    }
}

/// The newest row of a conversation, shaped for a list row.
public struct LastMessage: Decodable, Equatable, Sendable {
    /// One line of the row's content, at most 120 characters.
    public let preview: String
    /// Who wrote it: the caller or the agent.
    public let role: MessageRole
    /// When it was written.
    public let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case preview
        case role
        case createdAt = "created_at"
    }
}

/// One row of `GET /api/chat/conversations`.
public struct ConversationSummary: Decodable, Equatable, Identifiable, Sendable {
    /// The conversation id.
    public let id: String
    /// The conversation title.
    public let title: String
    /// The model the conversation runs on.
    public let model: String
    /// How many `user` and `assistant` rows it holds.
    public let messageCount: Int
    /// The tokens it has used.
    public let totalTokens: Int
    /// The agent bound to the conversation, if any. A room row opened by
    /// `POST /api/chat/groups/{id}/room` starts unbound; the group's agent answers.
    public let agentID: String?
    /// That agent's `@handle`.
    public let agentHandle: String?
    /// That agent's title.
    public let agentTitle: String?
    /// The group whose room this conversation is in.
    public let groupID: String?
    /// That group's name.
    public let groupName: String?
    /// The channel the conversation started on (`web`, `mobile`, `telegram`, …).
    public let channelType: String?
    /// When `/reset` archived the thread; `nil` while it is active.
    public let archivedAt: Date?
    /// Whether this is the caller's personal thread.
    public let personal: Bool
    /// The athlete a human coach's thread works on.
    public let subjectUserID: String?
    /// The group that thread acts under.
    public let subjectGroupID: String?
    /// The athlete's roster name.
    public let subjectDisplayName: String?
    /// The room's one athlete, when the reader is the group's human coach.
    public let soloAthlete: SoloAthlete?
    /// The newest row; `nil` for an empty conversation.
    public let lastMessage: LastMessage?
    /// The caller's own unread rows. Rows other members wrote live in the room's transcript and
    /// are never counted here.
    public let unreadCount: Int
    /// When the conversation was created.
    public let createdAt: Date
    /// When it last changed. The list is sorted on this, newest first.
    public let updatedAt: Date

    /// What the row is: a room when it is bound to a group, else a coach's subject thread when
    /// it names an athlete, else a direct thread.
    public var kind: ConversationKind {
        if let groupID {
            return .room(groupID: groupID)
        }
        if let subjectUserID {
            return .subject(athleteUserID: subjectUserID)
        }
        return .direct
    }

    /// Whether an outside app owns the thread: one an API key or an A2A agent started. It is read
    /// here and answered from that app, since the server refuses a post on it (dravr-platform
    /// carnet#1966). The web reads the same two channels (`isOutsideAppThread`).
    public var isOutsideApp: Bool {
        channelType == "api" || channelType == "a2a"
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case model
        case messageCount = "message_count"
        case totalTokens = "total_tokens"
        case agentID = "agent_id"
        case agentHandle = "agent_handle"
        case agentTitle = "agent_title"
        case groupID = "group_id"
        case groupName = "group_name"
        case channelType = "channel_type"
        case archivedAt = "archived_at"
        case personal
        case subjectUserID = "subject_user_id"
        case subjectGroupID = "subject_group_id"
        case subjectDisplayName = "subject_display_name"
        case soloAthlete = "solo_athlete"
        case lastMessage = "last_message"
        case unreadCount = "unread_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

/// One page of the conversation list, newest activity first.
public struct ConversationList: Decodable, Equatable, Sendable {
    /// The page.
    public let conversations: [ConversationSummary]
    /// How many conversations the caller is in altogether: the number to page against.
    public let total: Int

    /// The largest page `GET /api/chat/conversations` serves. Home reads one such page: a person
    /// in more threads than this sees the newest ones, which is the order the list is sorted in.
    public static let largestPage = 200

    /// The rows that are group rooms, in the order the server listed them.
    public var rooms: [ConversationSummary] {
        conversations.filter { $0.groupID != nil }
    }
}

/// A conversation as the routes that open or create one answer.
public struct Conversation: Decodable, Equatable, Identifiable, Sendable {
    /// The conversation id.
    public let id: String
    /// The conversation title.
    public let title: String
    /// The model the conversation runs on.
    public let model: String
    /// The agent bound to the conversation, if any.
    public let agentID: String?
    /// The group whose room this conversation is in.
    public let groupID: String?
    /// The tokens it has used.
    public let totalTokens: Int
    /// When the conversation was created.
    public let createdAt: Date
    /// When it last changed.
    public let updatedAt: Date
    /// Whether this is the caller's personal thread.
    public let personal: Bool
    /// The athlete a human coach's thread works on.
    public let subjectUserID: String?
    /// The group that thread acts under.
    public let subjectGroupID: String?
    /// The athlete's roster name.
    public let subjectDisplayName: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case model
        case agentID = "agent_id"
        case groupID = "group_id"
        case totalTokens = "total_tokens"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case personal
        case subjectUserID = "subject_user_id"
        case subjectGroupID = "subject_group_id"
        case subjectDisplayName = "subject_display_name"
    }
}
