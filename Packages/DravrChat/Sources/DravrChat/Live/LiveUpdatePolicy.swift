// ABOUTME: When an open thread reads the server again: every four seconds while a reply is awaited, and on foreground.
// ABOUTME: The server pushes nothing for threads, so this policy is the whole of a thread's live updates.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// What the policy reads to decide whether a thread polls.
public struct LiveConditions: Equatable, Sendable {
    /// The server says a reply to the caller's question is still being written.
    public var awaitingReply: Bool
    /// A turn's stream is open here: its own events write the reply, and a read racing it
    /// would drop rows.
    public var isStreaming: Bool
    /// The thread is on screen in the foreground.
    public var isForeground: Bool

    /// A thread no one watches: it never polls.
    public static let unwatched = Self(awaitingReply: false, isStreaming: false, isForeground: false)

    /// Creates the conditions.
    public init(awaitingReply: Bool, isStreaming: Bool, isForeground: Bool) {
        self.awaitingReply = awaitingReply
        self.isStreaming = isStreaming
        self.isForeground = isForeground
    }
}

/// The live-update rules of an open thread.
///
/// There is no push channel for threads: no WebSocket, no standing event stream. The only stream
/// is the response body of the caller's own send. Everything else is a read: another member's
/// message, a message from the group's bound messaging chat or a coach's correction appears on
/// the next one. The rules are the web client's (`useChatThread.ts` in dravr-platform):
///
/// - while the server reports a reply still being written and nothing streams here, read the
///   thread again every ``awaitingReplyInterval``;
/// - when the thread returns to the foreground, read it once.
///
/// The clock is injected, so a test advances time instead of waiting for it.
public struct LiveUpdatePolicy: Sendable {
    /// How often an awaited reply is looked for.
    public static let standardAwaitingReplyInterval: Duration = .seconds(4)

    /// How long to wait between two reads while a reply is awaited.
    public let awaitingReplyInterval: Duration
    private let clock: any Clock<Duration>

    /// Creates the policy.
    ///
    /// - Parameters:
    ///   - clock: what measures the wait between two reads; `ContinuousClock()` in the app.
    ///   - awaitingReplyInterval: how long to wait between two reads while a reply is awaited.
    public init(
        clock: any Clock<Duration>,
        awaitingReplyInterval: Duration = Self.standardAwaitingReplyInterval
    ) {
        self.clock = clock
        self.awaitingReplyInterval = awaitingReplyInterval
    }

    /// How long to wait before the next read, or `nil` when the thread does not poll.
    public func pollDelay(for conditions: LiveConditions) -> Duration? {
        conditions.awaitingReply && !conditions.isStreaming && conditions.isForeground ? awaitingReplyInterval : nil
    }

    /// Whether a change of foreground state calls for one read: only the return to the
    /// foreground does.
    public func readsOnForegroundChange(from wasForeground: Bool, to isForeground: Bool) -> Bool {
        !wasForeground && isForeground
    }

    /// Reads the thread on the policy's cadence until the conditions stop calling for it or the
    /// task is cancelled.
    ///
    /// The conditions are read again after each wait, so a reply that landed, a turn that began
    /// or a thread that left the foreground during the wait ends the polling without a read.
    ///
    /// - Parameters:
    ///   - conditions: the thread's conditions now.
    ///   - read: reads the thread again.
    public func poll(while conditions: () -> LiveConditions, read: () async -> Void) async {
        while let delay = pollDelay(for: conditions()) {
            do {
                try await clock.sleep(for: delay)
            } catch {
                return
            }
            guard pollDelay(for: conditions()) != nil else {
                return
            }
            await read()
        }
    }
}
