// ABOUTME: One consistent reading of the athlete's plan: the season and the calendar of the week shown.
// ABOUTME: What the Week sheet renders from, as a value: the week, the plan's week over it, and how far it pages.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The athlete's plan as last read: the season card, and the calendar of one Monday-to-Sunday
/// week, the one holding today unless the athlete paged to another.
public struct PlanSnapshot: Equatable, Sendable {
    /// The athlete's active season, or `nil` when they have none.
    public let season: PlanCard?
    /// The Monday-to-Sunday week shown: planned entries and recorded workouts.
    public let calendar: CalendarResponse

    /// Creates a snapshot from the two reads.
    public init(season: PlanCard?, calendar: CalendarResponse) {
        self.season = season
        self.calendar = calendar
    }

    /// The athlete's civil today, as the server computed it from the zone stored on the account.
    ///
    /// It is the calendar read's, because the days come from that read. The season card is
    /// projected by a second request, so across the athlete's midnight its `current` marks can
    /// trail this date until the next refresh.
    public var today: CivilDate {
        calendar.today
    }

    /// The zone the athlete's days are computed in, the account's: the one a workout's start time
    /// is shown in and whose midnight turns ``today``.
    public var timeZone: TimeZone {
        calendar.timeZone
    }

    /// The Monday-to-Sunday span of the week shown: the one the calendar was read for.
    public var weekSpan: CalendarSpan {
        CalendarSpan.week(containing: calendar.first)
    }

    /// The seven days, Monday to Sunday, of the week shown.
    public var week: [CalendarDay] {
        weekSpan.days.map { calendar.day(on: $0) }
    }

    /// Whether the week shown is the one holding today.
    public var isThisWeek: Bool {
        weekSpan.contains(today)
    }

    /// The plan's week over the week shown, when the plan holds one starting on its Monday.
    public var planWeek: PlanWeek? {
        calendar.planWeeks?.first { $0.weekStart.civil == weekSpan.first }
    }

    /// The season phase covering today, when one does.
    public var currentPhase: PlanPhase? {
        season?.currentPhase
    }

    /// Whether a day of the week shown is before the first one the server keeps workouts for, so
    /// the week's recorded side is not complete.
    public var reachesBeforeHistory: Bool {
        weekSpan.first < calendar.historyStart
    }
}
