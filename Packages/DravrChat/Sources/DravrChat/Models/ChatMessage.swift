// ABOUTME: One row of a conversation and one window of its messages, as the messages route serves them.
// ABOUTME: Mirrors MessageResponse and MessagesListResponse; open-ended values stay as the server spelled them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Who a row speaks as.
///
/// Open-ended: a role this build has never heard of still decodes, and is not drawn.
public struct MessageRole: RawRepresentable, Hashable, Codable, Sendable {
    /// The role as the server spells it.
    public let rawValue: String

    /// Creates a role from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The person's own words.
    public static let user = Self(rawValue: "user")
    /// The agent's reply, or anything that speaks from the agent's side of the thread.
    public static let assistant = Self(rawValue: "assistant")
    /// A row the platform wrote, such as a topic divider.
    public static let system = Self(rawValue: "system")
    /// The model asking for a tool. Plumbing: never drawn.
    public static let toolCall = Self(rawValue: "tool_call")
    /// A tool's answer to the model. Plumbing: never drawn.
    public static let toolResult = Self(rawValue: "tool_result")

    /// Whether a thread shows rows of this role. The two tool roles hold the model's own
    /// scaffolding and must never reach the screen.
    public var isDisplayed: Bool {
        self != .toolCall && self != .toolResult
    }
}

/// The `finish_reason` stamps the platform writes itself. Any other value is the provider's own.
public enum FinishReason {
    /// A slash-command turn: both the `/…` line and its answer.
    public static let command = "command"
    /// An agent's opening row, posted when it was bound into the thread.
    public static let agentWelcome = "agent_welcome"
    /// A contentless `system` row that opens a topic, drawn as a dated rule.
    public static let divider = "divider"
    /// The notice that closes a question the person stopped.
    public static let stopped = "stopped"
    /// The notice the platform stores in place of the reply when a turn failed.
    public static let interrupted = "interrupted"
}

/// One control a reply offers.
public struct MessageAction: Decodable, Equatable, Sendable {
    /// The `action_type` that sends ``value`` as the person's next message.
    public static let postback = "postback"
    /// The `action_type` that opens ``value`` as a URL.
    public static let url = "url"

    /// The button's label.
    public let label: String
    /// What pressing it does: ``postback`` or ``url``. Any other kind is ignored.
    public let actionType: String
    /// The text to send, or the absolute URL to open.
    public let value: String

    private enum CodingKeys: String, CodingKey {
        case label
        case actionType = "action_type"
        case value
    }
}

/// The controls a reply carries, with the title of their group.
public struct MessageActions: Decodable, Equatable, Sendable {
    /// The group's label, such as a picker's card title.
    public let title: String?
    /// The controls, in order.
    public let actions: [MessageAction]
}

/// What the envelope check found on a reply's sessions, in the platform's own sentences.
public struct EnvelopeNotice: Decodable, Equatable, Sendable {
    /// The notice's heading.
    public let heading: String
    /// One line per session.
    public let lines: [String]
}

/// An athlete's room words, quoted by their coach's question.
public struct RoomQuote: Decodable, Equatable, Sendable {
    /// The room transcript entry quoted.
    public let entryID: String
    /// The athlete who wrote it.
    public let authorUserID: String
    /// The athlete's roster name when it was quoted.
    public let authorDisplayName: String
    /// The athlete's words.
    public let content: String
    /// When the athlete wrote them.
    public let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case entryID = "entry_id"
        case authorUserID = "author_user_id"
        case authorDisplayName = "author_display_name"
        case content
        case createdAt = "created_at"
    }
}

/// One row of a conversation.
public struct ChatMessage: Decodable, Equatable, Identifiable, Sendable {
    /// The row id. Never a room transcript entry's id.
    public let id: String
    /// Who the row speaks as.
    public let role: MessageRole
    /// The row's text. May hold `⟦viz:N⟧` markers that index ``sceneBlocks``.
    public let content: String
    /// The row's token count, when known.
    public let tokenCount: Int?
    /// The row's resolved visual blocks, a JSON-encoded array kept exactly as it arrived. Absent
    /// on a live turn, whose scenes ride the block list.
    public let sceneBlocks: String?
    /// Why the row ended: one of ``FinishReason`` or the provider's own reason.
    public let finishReason: String?
    /// The controls a stored command reply carried.
    public let actions: MessageActions?
    /// The envelope notice a stored reply carried.
    public let envelopeNotice: EnvelopeNotice?
    /// The channel the turn that wrote the row came over (`web`, `mobile`, `telegram`, …).
    public let channelType: String?
    /// The room words a coach's question quotes.
    public let quote: RoomQuote?
    /// The card of the athlete's tap answer to the day's check-in, on the row that answer posted.
    public let checkIn: CheckInCard?
    /// When the row was written.
    public let createdAt: Date
    /// On a reply: whether its turn was blocked or called a tool that writes. `nil` when unknown.
    public let turnAttemptedWrite: Bool?
    /// On a reply: the id of the agent that answered it. An `@mention` hands one turn to another
    /// agent than the thread's, so this can differ from the thread's agent. `nil` for a row from
    /// before the field and for a row no agent spoke.
    public let answeredBy: String?
    /// ``answeredBy``'s title in the reader's locale, resolved when the row is served. `nil` with the
    /// id, and when the agent can no longer be read.
    public let answeredByTitle: String?

    /// Creates a row. The server's rows are decoded; the thread builds the rows it shows from
    /// the room and the one it shows while a message is being sent.
    public init(
        id: String,
        role: MessageRole,
        content: String,
        createdAt: Date,
        tokenCount: Int? = nil,
        sceneBlocks: String? = nil,
        finishReason: String? = nil,
        actions: MessageActions? = nil,
        envelopeNotice: EnvelopeNotice? = nil,
        channelType: String? = nil,
        quote: RoomQuote? = nil,
        checkIn: CheckInCard? = nil,
        turnAttemptedWrite: Bool? = nil,
        answeredBy: String? = nil,
        answeredByTitle: String? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.createdAt = createdAt
        self.tokenCount = tokenCount
        self.sceneBlocks = sceneBlocks
        self.finishReason = finishReason
        self.actions = actions
        self.envelopeNotice = envelopeNotice
        self.channelType = channelType
        self.quote = quote
        self.checkIn = checkIn
        self.turnAttemptedWrite = turnAttemptedWrite
        self.answeredBy = answeredBy
        self.answeredByTitle = answeredByTitle
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case role
        case content
        case tokenCount = "token_count"
        case sceneBlocks = "scene_blocks"
        case finishReason = "finish_reason"
        case actions
        case envelopeNotice = "envelope_notice"
        case channelType = "channel_type"
        case quote
        case checkIn = "check_in"
        case createdAt = "created_at"
        case turnAttemptedWrite = "turn_attempted_write"
        case answeredBy = "answered_by"
        case answeredByTitle = "answered_by_title"
    }
}

/// The caller's thumbs up or down on one reply.
public struct MessageFeedback: Decodable, Equatable, Sendable {
    /// The reply the feedback is on.
    public let messageID: String
    /// `up` or `down`.
    public let rating: String
    /// The reason typed with a thumbs down.
    public let comment: String?

    private enum CodingKeys: String, CodingKey {
        case messageID = "message_id"
        case rating
        case comment
    }
}

/// The caller's question whose reply the server is still writing.
///
/// A turn runs detached from the request that started it and its reply streams only on that
/// request's body, so this is the only thing that tells a client which reopened the thread
/// mid-turn that a reply is coming.
public struct AwaitingReply: Decodable, Equatable, Sendable {
    /// The id of the question row.
    public let questionID: String
    /// When the question was asked.
    public let askedAt: Date

    private enum CodingKeys: String, CodingKey {
        case questionID = "question_id"
        case askedAt = "asked_at"
    }
}

/// One window of a conversation's messages, oldest first.
public struct MessagePage: Decodable, Equatable, Sendable {
    /// The rows of the window, oldest first, tool plumbing included.
    public let messages: [ChatMessage]
    /// The caller's feedback on these rows.
    public let feedback: [MessageFeedback]
    /// Whether older rows remain before the first one served.
    public let hasMore: Bool
    /// The question a turn is still answering; set only on the newest window.
    public let awaitingReply: AwaitingReply?

    private enum CodingKeys: String, CodingKey {
        case messages
        case feedback
        case hasMore = "has_more"
        case awaitingReply = "awaiting_reply"
    }
}
