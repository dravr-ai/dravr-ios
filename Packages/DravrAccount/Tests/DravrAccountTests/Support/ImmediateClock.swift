// ABOUTME: A clock whose every sleep ends at once and is recorded, for the waits between number-match polls.
// ABOUTME: Time jumps to each deadline, so a test reads how long the model asked to wait without spending it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Synchronization

/// A `Clock` that never makes a task wait.
///
/// A test double: a number match waits two seconds between polls on `ContinuousClock`, which a
/// test has no reason to spend. It behaves like a continuous clock whose time jumps to each
/// deadline it is asked to sleep until, and a cancelled task's sleep throws as the real one does.
final class ImmediateClock: Clock, Sendable {
    struct Instant: InstantProtocol {
        let offset: Duration

        func advanced(by duration: Duration) -> Self {
            Self(offset: offset + duration)
        }

        func duration(to other: Self) -> Duration {
            other.offset - offset
        }

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    private struct State {
        var now = Instant(offset: .zero)
        var waits: [Duration] = []
    }

    private let state = Mutex(State())

    var now: Instant {
        state.withLock { $0.now }
    }

    var minimumResolution: Duration {
        .zero
    }

    /// Every wait asked for, oldest first.
    var waits: [Duration] {
        state.withLock { $0.waits }
    }

    /// Moves time on by `duration` without a sleep, as a request that took that long would.
    func advance(by duration: Duration) {
        state.withLock { $0.now = $0.now.advanced(by: duration) }
    }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        try Task.checkCancellation()
        state.withLock { state in
            state.waits.append(state.now.duration(to: deadline))
            state.now = max(state.now, deadline)
        }
    }
}
