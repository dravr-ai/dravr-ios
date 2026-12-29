// ABOUTME: What it takes to open one thread: its conversation, its room if it is one, and the names its header shows.
// ABOUTME: Built from a row of the conversation list or from the personal thread, so both open the same way.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One thread the app can open: a navigation value and the arguments of its ``ThreadStore``.
///
/// ```swift
/// NavigationLink(value: ThreadAddress(room)) { RoomRow(...) }
/// let store = ThreadStore(conversationID: address.conversationID, groupID: address.groupID, service: service)
/// ```
public struct ThreadAddress: Hashable, Identifiable, Sendable {
    /// The caller's conversation, which a send posts to.
    public let conversationID: String
    /// The group whose room the thread is, or `nil` for a thread that is its conversation alone.
    public let groupID: String?
    /// The server's name for the thread: the group's name for a room, the conversation's title
    /// otherwise. Empty when the server holds none; the view words that case. The app shows
    /// ``name(productName:)``, which is this for every thread but the reader's own.
    public let title: String
    /// The title of the agent bound to the conversation, when the server names one.
    public let agentTitle: String?
    /// Whether this is the caller's personal thread.
    public let isPersonal: Bool
    /// Whether an outside app owns the thread (``ConversationSummary/isOutsideApp``): read here,
    /// answered from that app.
    public let isOutsideApp: Bool

    /// The thread's identity in a list and in a navigation path.
    public var id: String {
        conversationID
    }

    /// Whether the thread is a group room, composed from the caller's conversation and the
    /// room's transcript.
    public var isRoom: Bool {
        groupID != nil
    }

    /// Whether the thread is the caller's own: their personal thread, which no other member reads
    /// and which is about no one else. A control under a reply there that acts on an account (a
    /// reconnect) acts on the caller's; in a group room or a coach's thread about an athlete the
    /// reply may be about someone else's account, so such a control opens the server's link.
    public var isCallersOwn: Bool {
        isPersonal && !isRoom
    }

    /// The name the thread goes by in the list and in its header.
    ///
    /// The reader's own thread is their thread with the product, whose agent speaks as the product
    /// (``AgentNaming``): it goes by the product's name, whatever the server titles the
    /// conversation (its agent's title, or the dated title of a thread with none). Any other
    /// thread goes by ``title``, empty when the server holds none.
    ///
    /// - Parameter productName: the product's name.
    /// - Returns: the product's name for the reader's own thread, ``title`` for any other.
    public func name(productName: String) -> String {
        isCallersOwn ? productName : title
    }

    /// Creates an address from its parts.
    public init(
        conversationID: String, groupID: String?, title: String, agentTitle: String?, isPersonal: Bool,
        isOutsideApp: Bool
    ) {
        self.conversationID = conversationID
        self.groupID = groupID
        self.title = title
        self.agentTitle = agentTitle
        self.isPersonal = isPersonal
        self.isOutsideApp = isOutsideApp
    }

    /// The address of a row of the conversation list.
    public init(_ summary: ConversationSummary) {
        self.init(
            conversationID: summary.id, groupID: summary.groupID, title: summary.groupName ?? summary.title,
            agentTitle: summary.agentTitle, isPersonal: summary.personal, isOutsideApp: summary.isOutsideApp)
    }

    /// The address of the personal thread as the server resolves it, with the agent that leads it.
    /// The app opens no outside app's thread that way.
    public init(_ thread: PersonalThread) {
        let conversation = thread.conversation
        self.init(
            conversationID: conversation.id, groupID: conversation.groupID, title: conversation.title,
            agentTitle: thread.agentTitle, isPersonal: conversation.personal, isOutsideApp: false)
    }

    /// The address of a conversation a route opened, such as a topic in the personal thread. That
    /// answer names no agent title, and the app opens no outside app's thread that way.
    public init(_ conversation: Conversation) {
        self.init(
            conversationID: conversation.id, groupID: conversation.groupID, title: conversation.title,
            agentTitle: nil, isPersonal: conversation.personal, isOutsideApp: false)
    }
}
