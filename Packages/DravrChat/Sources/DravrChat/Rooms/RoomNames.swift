// ABOUTME: The names a room goes by: the agent answering its thread, and the initials its avatar shows.
// ABOUTME: Pure readings of the group's and the conversation's titles; the views draw them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The title the agent answering a thread goes by.
///
/// One answer for the whole thread: its header, every reply, the "is writing" line and the
/// composer name the same agent.
///
/// ```swift
/// let agent = ThreadAgent.title(groupAgentTitle: group?.agentTitle, conversationAgentTitle: address.agentTitle)
///     ?? productName
/// ```
public enum ThreadAgent {
    /// The agent's title, or `nil` when neither the group nor the conversation names one.
    ///
    /// A room is answered by its group's agent, so the group's title comes first: the server
    /// leaves a member's room conversation unbound (`agent_title` null) and lets the group's agent
    /// answer it. A conversation names its own agent only when one is bound to it.
    ///
    /// - Parameters:
    ///   - groupAgentTitle: the room's group's agent, from `GET /api/groups/{id}`; `nil` for a thread
    ///     that is not a room, or before the group is read.
    ///   - conversationAgentTitle: the agent bound to the conversation, from the conversation list.
    /// - Returns: the first of the two that is not empty.
    public static func title(groupAgentTitle: String?, conversationAgentTitle: String?) -> String? {
        [groupAgentTitle, conversationAgentTitle].lazy.compactMap { $0 }.first { !$0.isEmpty }
    }
}

extension ThreadAgent {
    /// The title a reply is headed with: the agent that answered it when its row says so, else the
    /// thread's agent.
    ///
    /// An `@mention` hands one turn to another agent than the thread's, and the server stores who
    /// answered on that row and serves its title in the reader's locale.
    ///
    /// - Parameters:
    ///   - answeredByTitle: the row's `answered_by_title`.
    ///   - threadTitle: the thread's agent, from ``title(groupAgentTitle:conversationAgentTitle:)``.
    /// - Returns: `answeredByTitle` unless it is absent or empty.
    public static func reply(answeredByTitle: String?, threadTitle: String) -> String {
        guard let answeredByTitle, !answeredByTitle.isEmpty else { return threadTitle }
        return answeredByTitle
    }
}

/// The initials a room's avatar shows.
public enum RoomInitials {
    /// The initials of `name`: the first letter of its first word and of its last word, so
    /// "Club du samedi" reads "CS"; one word gives its first letter. A word that starts with no
    /// letter (a digit, an emoji, a dash) is skipped. Empty when no word starts with a letter, and
    /// the avatar then shows a symbol.
    ///
    /// - Parameters:
    ///   - name: the room's name as the server spells it.
    ///   - locale: the locale the letters are uppercased in.
    /// - Returns: one or two uppercased letters, or an empty string.
    public static func of(_ name: String, locale: Locale = .current) -> String {
        let firsts = name.split(whereSeparator: \.isWhitespace).compactMap { word in
            word.first.flatMap { $0.isLetter ? $0 : nil }
        }
        guard let first = firsts.first else {
            return ""
        }
        let letters = firsts.count > 1 ? [first, firsts[firsts.count - 1]] : [first]
        return letters.map { String($0).uppercased(with: locale) }.joined()
    }
}
