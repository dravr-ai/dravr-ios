// ABOUTME: The clock boundary of the plan domain: the current instant and the zone the device is set to.
// ABOUTME: Only a first guess at the athlete's day; the server's `today` replaces it as soon as one arrives.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// What time it is, and where.
///
/// The athlete's civil day is the server's to decide: it is computed there from the time zone
/// stored on the account, and every plan read answers it as `today`. The device clock is used
/// for one thing only, choosing which week to ask for before any answer has arrived. A phone
/// carried across zones, or set to another zone than the account, can therefore start one day
/// off, and the first answer corrects it.
public protocol PlanClock: Sendable {
    /// The current instant.
    func now() -> Date
    /// The time zone the device is set to.
    func timeZone() -> TimeZone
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
}
