// ABOUTME: The clock boundary of the plan domain: the current instant, the device's zone, and waiting for an instant.
// ABOUTME: The device's day is only a first guess at the athlete's; the server's `today` and zone replace it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// What time it is, and where, and a way to wait for a later instant.
///
/// The athlete's civil day is the server's to decide: it is computed there from the time zone
/// stored on the account, and every calendar read answers it as `today` with that zone. The
/// device's zone is used only before any answer has arrived, to choose which week to ask for.
/// A phone carried across zones, or set to another zone than the account, can therefore start
/// one day off, and the first answer corrects it.
public protocol PlanClock: Sendable {
    /// The current instant.
    func now() -> Date
    /// The time zone the device is set to.
    func timeZone() -> TimeZone
    /// Returns once ``now()`` has reached `deadline`, or at once when it already has.
    ///
    /// - Throws: `CancellationError` when the calling task is cancelled first.
    func sleep(until deadline: Date) async throws
}

extension PlanClock {
    /// The device's civil day: where ``now()`` falls in ``timeZone()``.
    public func today() -> CivilDate {
        CivilDate(now(), in: timeZone())
    }
}

/// ``PlanClock`` on the system clock and the system time zone.
public struct SystemPlanClock: PlanClock {
    /// Creates the clock.
    public init() {}

    /// The current instant.
    public func now() -> Date {
        Date.now
    }

    /// The zone the device is set to, read at each call so a change of zone is followed.
    public func timeZone() -> TimeZone {
        TimeZone.autoupdatingCurrent
    }

    /// Waits on the continuous clock, which keeps counting while the device sleeps, so a wait
    /// that spans a locked night still ends at its deadline.
    public func sleep(until deadline: Date) async throws {
        let remaining = deadline.timeIntervalSince(now())
        guard remaining > 0 else {
            return
        }
        try await Task.sleep(until: .now + .seconds(remaining), clock: .continuous)
    }
}
