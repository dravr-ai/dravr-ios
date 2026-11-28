// ABOUTME: A clock whose time moves only when a test advances it, for the live-update polling tests.
// ABOUTME: Sleepers wake when the clock passes their deadline, or with CancellationError when their task is cancelled.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Synchronization

/// A `Clock` a test drives by hand.
///
/// A test double. It exists because the polling cadence is four seconds of wall time: a test on
/// `ContinuousClock` would wait for real, and could not say exactly how many reads a span of time
/// produces. It behaves like a real clock: `sleep(until:)` returns once the time reaches the
/// deadline, at once for a deadline already past, and throws `CancellationError` when the
/// sleeping task is cancelled. The live `ContinuousClock` is what `ThreadStore` gets by default.
final class ManualClock: Clock, Sendable {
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

    private struct Sleeper {
        let id: Int
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var sleepers: [Sleeper] = []
        var nextID = 0
        var cancelled: Set<Int> = []
    }

    private let state = Mutex(State())

    var now: Instant {
        state.withLock { $0.now }
    }

    var minimumResolution: Duration {
        .zero
    }

    /// How many tasks are asleep on the clock.
    var sleeperCount: Int {
        state.withLock { $0.sleepers.count }
    }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = state.withLock { state in
            state.nextID += 1
            return state.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let outcome: Result<Void, any Error>? = state.withLock { state in
                    if state.cancelled.contains(id) {
                        return .failure(CancellationError())
                    }
                    if deadline <= state.now {
                        return .success(())
                    }
                    state.sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return nil
                }
                if let outcome {
                    continuation.resume(with: outcome)
                }
            }
        } onCancel: {
            let sleeper = state.withLock { state -> Sleeper? in
                state.cancelled.insert(id)
                guard let index = state.sleepers.firstIndex(where: { $0.id == id }) else {
                    return nil
                }
                return state.sleepers.remove(at: index)
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves the time forward and wakes every sleeper whose deadline it reaches.
    func advance(by duration: Duration) {
        let woken = state.withLock { state -> [Sleeper] in
            state.now = state.now.advanced(by: duration)
            let now = state.now
            let due = state.sleepers.filter { $0.deadline <= now }
            state.sleepers.removeAll { $0.deadline <= now }
            return due
        }
        for sleeper in woken {
            sleeper.continuation.resume()
        }
    }
}

/// The number of yields a test waits for an asynchronous effect before it gives up. Generous: a
/// loaded CI machine can take many turns of the executor to run a woken task.
private let settleAttempts = 10_000

/// Yields until `condition` holds, or gives up after ``settleAttempts`` turns so a broken
/// expectation fails the test instead of hanging it. Returns whether the condition held.
@discardableResult
func settle(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<settleAttempts {
        if condition() {
            return true
        }
        await Task.yield()
    }
    return condition()
}
