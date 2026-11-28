// ABOUTME: One finished chat turn: the stored question, the reply with its blocks, and what the turn moved.
// ABOUTME: Mirrors TurnResponse; it is the payload of a `done` frame and the whole body of a slash command's answer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The agent's side of a finished turn.
public struct AssistantTurn: Decodable, Equatable, Sendable {
    /// The stored reply row. Its scenes, controls, notice and quote are always absent here:
    /// a live turn's cards ride ``blocks``.
    public let message: ChatMessage
    /// What to draw, in order.
    public let blocks: [ReplyBlock]
    /// Why the reply ended: one of ``FinishReason`` or the provider's own reason.
    public let finishReason: String?

    private enum CodingKeys: String, CodingKey {
        case message
        case blocks
        case finishReason = "finish_reason"
    }
}

/// Cost and provenance facts about a turn. Not for drawing.
public struct TurnTelemetry: Decodable, Equatable, Sendable {
    /// The model the turn ran on.
    public let model: String
    /// The provider the turn ran through.
    public let providerName: String
    /// How many tool calls the turn made.
    public let toolCallsCount: Int
    /// The name of every tool called, in call order.
    public let toolsCalled: [String]
    /// The wall time of the turn, in milliseconds.
    public let executionTimeMilliseconds: Int
    /// Request parameters the provider reported ignoring; absent when it honoured all of them.
    public let providerWarnings: [String]?

    private enum CodingKeys: String, CodingKey {
        case model
        case providerName = "provider_name"
        case toolCallsCount = "tool_calls_count"
        case toolsCalled = "tools_called"
        case executionTimeMilliseconds = "execution_time_ms"
        case providerWarnings = "provider_warnings"
    }
}

/// One finished chat turn.
public struct TurnEnvelope: Decodable, Equatable, Sendable {
    /// The turn's correlation id.
    public let turnID: String
    /// The person's line as the server stored it.
    public let userMessage: ChatMessage
    /// What the agent produced.
    public let assistant: AssistantTurn
    /// The conversation's `updated_at` after the turn landed.
    public let conversationUpdatedAt: Date
    /// The conversation the person is now on, when the turn moved them (`/reset`,
    /// `/group create`). The client opens it instead of the one it posted to.
    public let rotatedToConversationID: String?
    /// The divider of the topic the turn opened in the personal thread. The divider was written
    /// before the turn's own rows, so the client reads the thread again to draw it in place.
    public let openedTopicDividerID: String?
    /// The opening an agent posted because the turn bound it into the thread. Appended after
    /// the reply.
    public let welcomeMessage: ChatMessage?
    /// Cost and provenance facts.
    public let telemetry: TurnTelemetry

    private enum CodingKeys: String, CodingKey {
        case turnID = "turn_id"
        case userMessage = "user_message"
        case assistant
        case conversationUpdatedAt = "conversation_updated_at"
        case rotatedToConversationID = "rotated_to_conversation_id"
        case openedTopicDividerID = "opened_topic_divider_id"
        case welcomeMessage = "welcome_message"
        case telemetry
    }
}
