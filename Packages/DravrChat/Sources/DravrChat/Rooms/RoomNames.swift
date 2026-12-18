// ABOUTME: The names a thread goes by: the agent answering it, as the product or by its title, and a room's initials.
// ABOUTME: Pure readings of the group's, the conversation's and a reply's titles; the views draw them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The title the agent answering a thread goes by, as the server names it.
///
/// One answer for the whole thread; ``AgentNaming`` decides whether the thread shows it or the
/// product's name.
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

/// How a thread names the agent that answers it, to the person reading it.
///
/// In the reader's own thread the agent speaks as the product. Whichever specialist the server
/// routes a turn to, the reader is talking to Dravr there, so the header, every byline, the "is
/// replying" line and the composer give the product's name with no role tag after it, and the
/// specialist that answered a reply is told on demand, from its byline. In a room people speak
/// beside the agent, so it goes by its own title with its role tag, which sets it apart from them;
/// a coach's thread about an athlete names it the same way.
///
/// ```swift
/// let naming = AgentNaming(address: address, groupAgentTitle: group?.agentTitle, productName: brandName)
/// AgentMessage(prose, name: naming.signature(answeredByTitle: row.answeredByTitle), role: naming.showsRole ? role : nil)
/// ```
public struct AgentNaming: Equatable, Sendable {
    /// The name the thread gives its agent: in its header, on its composer and in its "is replying" line.
    public let name: String
    /// Whether the agent's role tag follows its name.
    public let showsRole: Bool

    /// The naming of `address`'s agent.
    ///
    /// - Parameters:
    ///   - address: the thread.
    ///   - groupAgentTitle: the room's group's agent, from `GET /api/groups/{id}`; `nil` for a
    ///     thread that is not a room, or before the group is read.
    ///   - productName: the product's name, which the reader's own thread gives its agent, and any
    ///     other thread whose agent the server does not name.
    public init(address: ThreadAddress, groupAgentTitle: String?, productName: String) {
        let speaksAsProduct = address.isCallersOwn
        let title = ThreadAgent.title(groupAgentTitle: groupAgentTitle, conversationAgentTitle: address.agentTitle)
        name = speaksAsProduct ? productName : title ?? productName
        showsRole = !speaksAsProduct
    }

    /// The name a reply is signed with: the product's in the reader's own thread; elsewhere the
    /// agent that answered it when its row says so, else the thread's.
    ///
    /// An `@mention` hands one turn to another agent than the thread's, and the server stores who
    /// answered on that row and serves its title in the reader's locale.
    ///
    /// - Parameter answeredByTitle: the row's `answered_by_title`.
    /// - Returns: ``name`` in the reader's own thread; elsewhere `answeredByTitle` unless it is
    ///   absent or empty, else ``name``.
    public func signature(answeredByTitle: String?) -> String {
        guard showsRole, let answeredByTitle, !answeredByTitle.isEmpty else {
            return name
        }
        return answeredByTitle
    }

    /// The specialist a reply signed with the product's name reveals on demand, or `nil` when there
    /// is none to reveal: the byline already names the agent, or the row names no agent.
    ///
    /// Only the row's own `answered_by_title` is revealed, never the thread's agent in its place:
    /// the server files it on every reply a model turn wrote, and a row without it (a welcome, a
    /// command's answer, a row from before the field) was not written by a specialist.
    ///
    /// - Parameter answeredByTitle: the row's `answered_by_title`.
    /// - Returns: `answeredByTitle` in the reader's own thread when it is not empty; `nil` otherwise.
    public func specialist(answeredByTitle: String?) -> String? {
        guard !showsRole, let answeredByTitle, !answeredByTitle.isEmpty else {
            return nil
        }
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
