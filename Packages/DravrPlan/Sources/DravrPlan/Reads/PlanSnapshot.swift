// ABOUTME: One consistent reading of the athlete's plan: the season and the week around their today.
// ABOUTME: What the Today strip and the Today and Week sheets render from, as a value.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The athlete's plan as last read: the season card and the calendar of the week holding today.
public struct PlanSnapshot: Equatable, Sendable {
    /// The athlete's active season, or `nil` when they have none.
    public let season: PlanCard?
    /// The Monday-to-Sunday week holding the athlete's today: planned entries and recorded workouts.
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

    /// Today: what the plan holds on it and what was recorded on it.
    public var todayDay: CalendarDay {
        calendar.day(on: today)
    }

    /// The seven days, Monday to Sunday, of the week holding today.
    public var week: [CalendarDay] {
        CalendarSpan.week(containing: today).days.map { calendar.day(on: $0) }
    }

    /// The plan week holding today, when the plan covers the week.
    public var currentWeek: PlanWeek? {
        calendar.planWeeks?.first(where: \.current)
    }

    /// The season phase covering today, when one does.
    public var currentPhase: PlanPhase? {
        season?.currentPhase
    }
}
