// ABOUTME: Decides what home is: the one thread itself, or the list of threads when there are several.
// ABOUTME: A pure reading of the conversation list and the personal thread, by the shell rule the design chose.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// What the app opens on.
///
/// The shell adapts to the person: someone in one thread lands in it, with no list to cross;
/// someone in several lands on the list of threads. The thread is home either way.
public enum HomeLayout: Equatable, Sendable {
    /// The person has one thread: it is the root.
    case thread(ThreadAddress)
    /// The person has several threads, newest activity first: the list is the root.
    case threads([ConversationSummary])
}

extension HomeLayout {
    /// The group rooms among the person's threads, in home's order: what a screen that reads one
    /// group at a time (the coach relationship in settings) walks.
    public var rooms: [ThreadAddress] {
        switch self {
        case .thread(let address):
            address.isRoom ? [address] : []
        case .threads(let summaries):
            summaries.map(ThreadAddress.init).filter(\.isRoom)
        }
    }
}

extension HomeLayout {
    /// The person's own thread, with the agent bound to it: `nil` when home lists none.
    public var personalThread: ThreadAddress? {
        switch self {
        case .thread(let address):
            address.isPersonal ? address : nil
        case .threads(let summaries):
            summaries.map(ThreadAddress.init).first(where: \.isPersonal)
        }
    }
}

/// The rule behind ``HomeLayout``.
public enum ThreadHome {
    /// The rows of the list a person counts as their threads: the rooms they are in and their
    /// personal thread, archived ones excluded.
    ///
    /// A human coach's thread about one athlete is left out: it belongs to the coach's side of
    /// the app, which lists athletes, not threads. Any other one-to-one conversation is an extra
    /// chat the person opened beside their personal thread, which the web lists in its history.
    public static func threads(in list: ConversationList) -> [ConversationSummary] {
        list.conversations.filter { summary in
            summary.archivedAt == nil && (summary.groupID != nil || summary.personal)
        }
    }

    /// Home, from the conversation list alone, or `nil` when it lists no thread: home is then the
    /// personal thread, which `GET /api/chat/personal` resolves, or a topic opens when there is none.
    ///
    /// The personal thread is asked for only when the list shows no thread, because the server
    /// adopts a thread as personal the first time it is asked: until then the list does not flag
    /// it, and that answer is the one every client agrees on.
    public static func layout(list: ConversationList) -> HomeLayout? {
        let threads = threads(in: list)
        switch threads.count {
        case 0:
            return nil
        case 1:
            return .thread(ThreadAddress(threads[0]))
        default:
            return .threads(threads)
        }
    }

    /// The thread the list names `conversationID`, addressed the way home opens it; `nil` when the
    /// list does not hold it. A turn that moved the person to another conversation (`/reset`, a
    /// group created) is followed to the row the list then holds for it.
    public static func address(of conversationID: String, in list: ConversationList) -> ThreadAddress? {
        list.conversations.first { $0.id == conversationID }.map(ThreadAddress.init)
    }
}
