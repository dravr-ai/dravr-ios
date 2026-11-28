// ABOUTME: The days one calendar read covers, both ends included, checked against the server's limits.
// ABOUTME: The span limit follows dravr-platform `crates/pierre-server/src/routes/athlete_home/calendar.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Why two dates do not make a span the calendar can be asked for.
public enum CalendarSpanError: Error, Equatable, Sendable {
    /// The last day is before the first.
    case endsBeforeStart(first: CivilDate, last: CivilDate)
    /// The span covers more days than one read answers.
    case tooLong(days: Int)
}

/// The days one calendar read covers, both ends included.
///
/// The server refuses a span that ends before it starts or covers more than
/// ``maximumDays`` days with `400 InvalidInput`; a span is checked here so that request is
/// never sent.
public struct CalendarSpan: Hashable, Sendable {
    /// The most days one read spans: the six weeks a month grid that starts on a Monday can need.
    public static let maximumDays = 42
    private static let daysPerWeek = 7

    /// The first day, sent as `from`.
    public let first: CivilDate
    /// The last day, included, sent as `to`.
    public let last: CivilDate

    /// Creates a span.
    ///
    /// - Throws: ``CalendarSpanError`` when `last` is before `first` or the span is too long.
    public init(first: CivilDate, last: CivilDate) throws(CalendarSpanError) {
        guard last >= first else {
            throw .endsBeforeStart(first: first, last: last)
        }
        let days = first.days(until: last) + 1
        guard days <= Self.maximumDays else {
            throw .tooLong(days: days)
        }
        self.first = first
        self.last = last
    }

    /// The Monday-to-Sunday week `date` falls in.
    public static func week(containing date: CivilDate) -> Self {
        let monday = date.mondayOfWeek
        return Self(checkedFirst: monday, last: monday.adding(days: daysPerWeek - 1))
    }

    /// Whether `date` is one of the days.
    public func contains(_ date: CivilDate) -> Bool {
        (first...last).contains(date)
    }

    /// Every day of the span, in order.
    public var days: [CivilDate] {
        (0...first.days(until: last)).map { first.adding(days: $0) }
    }

    /// A span whose ends are already known to be in order and within the limit.
    private init(checkedFirst first: CivilDate, last: CivilDate) {
        self.first = first
        self.last = last
    }
}
