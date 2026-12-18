// ABOUTME: Decides who a row of the list of threads names before its last message: the reader, a room's agent, or nobody.
// ABOUTME: A row never names the one it already is: a one-to-one thread's agent is its only other voice.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Who a row of the list of threads names before the last message it previews.
///
/// A name before the words says who spoke where the row does not already say it. In a room the
/// reader's own words and the agent's both land, so the row names them. A one-to-one thread
/// holds only the reader and its agent, and the row is the agent's (the reader's own thread is
/// named for the product its agent speaks as): naming the agent again before its words repeats
/// the row's own name, as "Dravr" over "Dravr: Available commands…" did.
///
/// ```swift
/// let line = PreviewAuthor(of: summary).map { author in
///     switch author {
///     case .reader: String(localized: L10n.Companion.Rooms.previewOwn(preview: preview))
///     case .agent(let name): String(localized: L10n.Companion.Rooms.previewOther(name: name, preview: preview))
///     case .unnamed: preview
///     }
/// }
/// ```
public enum PreviewAuthor: Equatable, Sendable {
    /// The reader's own words.
    case reader
    /// A room's agent, named because the room's row is not the agent's.
    case agent(name: String)
    /// The words stand alone: the row is already the agent's (a one-to-one thread), or the list
    /// does not know the room's agent and naming the product in its place would contradict the
    /// room's own header.
    case unnamed

    /// The author of `summary`'s last message, or `nil` for a thread with none.
    ///
    /// A room's agent is its group's, which the list does not carry: a member's room conversation
    /// is unbound (`agent_title` null) and the group's agent answers it. Reading every room's group
    /// on each read of the list would cost a request a row, so such a reply stands unnamed.
    public init?(of summary: ConversationSummary) {
        guard let last = summary.lastMessage else {
            return nil
        }
        if last.role == .user {
            self = .reader
        } else if summary.groupID != nil,
            let agent = ThreadAgent.title(groupAgentTitle: nil, conversationAgentTitle: summary.agentTitle)
        {
            self = .agent(name: agent)
        } else {
            self = .unnamed
        }
    }
}
