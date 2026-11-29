// ABOUTME: Decides what home is: the one thread itself, the list of threads, or no thread yet.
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
    /// The person has no thread yet: no room and no personal thread.
    case noThread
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
        case .noThread:
            []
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

    /// Home, from the conversation list and, when the list holds no thread, the personal thread
    /// `GET /api/chat/personal` resolved.
    ///
    /// The personal thread is asked for only when the list shows no thread, because the server
    /// adopts a thread as personal the first time it is asked: until then the list does not flag
    /// it, and that answer is the one every client agrees on.
    public static func layout(list: ConversationList, personal: Conversation?) -> HomeLayout {
        let threads = threads(in: list)
        switch threads.count {
        case 0:
            guard let personal, personal.subjectUserID == nil else {
                return .noThread
            }
            return .thread(ThreadAddress(personal))
        case 1:
            return .thread(ThreadAddress(threads[0]))
        default:
            return .threads(threads)
        }
    }
}
