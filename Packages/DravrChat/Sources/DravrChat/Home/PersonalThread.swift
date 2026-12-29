// ABOUTME: The person's own thread as the server resolves it: its conversation, and the title of the agent that leads it.
// ABOUTME: The title comes beside the conversation, not in it, already in the reader's language.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The person's own thread, as `GET /api/chat/personal` answers it.
public struct PersonalThread: Equatable, Sendable {
    /// The thread's conversation.
    public let conversation: Conversation
    /// The title of the agent that leads the thread, in the reader's language; `nil` when the
    /// server names none.
    public let agentTitle: String?

    /// Creates the thread from its parts.
    public init(conversation: Conversation, agentTitle: String?) {
        self.conversation = conversation
        self.agentTitle = agentTitle
    }
}
