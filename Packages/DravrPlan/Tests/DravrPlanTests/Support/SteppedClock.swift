// ABOUTME: A PlanClock whose time a test moves forward, recording every wait the store starts on it.
// ABOUTME: Lets the store's wait for the athlete's midnight be observed and ended without waiting for real.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Synchronization

/// A clock a test moves.
///
/// A test double. The system clock cannot be asked to reach a midnight on demand; this one
/// reaches whatever instant ``advance(to:)`` names, and every ``sleep(until:)`` whose deadline
/// that instant passes returns. `PlanClockTests` reads the live `SystemPlanClock`.
final class SteppedClock: PlanClock, Sendable {
    private struct Sleeper {
        let deadline: Date
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var instant: Date
        var deadlines: [Date] = []
        var sleepers: [Int: Sleeper] = [:]
        var nextSleeper = 0
    }

    private let zone: TimeZone
    private let state: Mutex<State>

    init(_ instant: Date, zone: TimeZone) {
        self.zone = zone
        self.state = Mutex(State(instant: instant))
    }

    /// Every deadline a wait was started for, in order.
    var deadlines: [Date] {
        state.withLock { $0.deadlines }
    }

    func now() -> Date {
        state.withLock { $0.instant }
    }

    func timeZone() -> TimeZone {
        zone
    }

    func sleep(until deadline: Date) async throws {
        let id = state.withLock { state in
            defer { state.nextSleeper += 1 }
            state.deadlines.append(deadline)
            return state.nextSleeper
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let waits = state.withLock { state in
                    guard deadline > state.instant, !Task.isCancelled else {
                        return false
                    }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return true
                }
                if !waits {
                    continuation.resume()
                }
            }
        } onCancel: {
            state.withLock { $0.sleepers.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
        }
        try Task.checkCancellation()
    }

    /// Moves the time to `instant` and ends every wait whose deadline it reaches.
    func advance(to instant: Date) {
        let due = state.withLock { state in
            state.instant = instant
            let due = state.sleepers.filter { $0.value.deadline <= instant }
            for id in due.keys {
                state.sleepers.removeValue(forKey: id)
            }
            return due.values.map(\.continuation)
        }
        for continuation in due {
            continuation.resume()
        }
    }
}
