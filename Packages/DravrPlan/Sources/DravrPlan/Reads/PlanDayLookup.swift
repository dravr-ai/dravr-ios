// ABOUTME: What the plan holds on one date, and what the calendar knows about one day.
// ABOUTME: A rest day, a day with sessions and a day the plan never reached are three different answers.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// What the plan holds on one date.
///
/// A date may hold several entries, in the order they are done: two sessions, or a rest entry
/// beside an optional one. The server sends the entries and no verdict, so this is the reading
/// every surface shares, the same one the web app makes of the same weeks.
public enum PlanDayLookup: Equatable, Sendable {
    /// At least one entry is a session. `entries` lists every entry of the date, rest included.
    case sessions(entries: [PlanDay], week: PlanWeek)
    /// The date holds only its rest entry: a day the plan keeps free.
    case rest(entries: [PlanDay], week: PlanWeek)
    /// The plan says nothing about the date: before it starts, after the weeks read, or a gap in
    /// a week. Never shown as rest, because the plan did not say rest.
    case uncovered

    /// Looks `date` up in a run of plan weeks: the card's shown weeks, or the weeks a calendar
    /// read answered.
    public init(weeks: [PlanWeek], on date: CivilDate) {
        for week in weeks {
            let entries = week.days.filter { $0.date.civil == date }
            guard !entries.isEmpty else {
                continue
            }
            self =
                entries.allSatisfy(\.isRest)
                ? .rest(entries: entries, week: week) : .sessions(entries: entries, week: week)
            return
        }
        self = .uncovered
    }

    /// Every entry of the date, in order; none when the plan does not cover it.
    public var entries: [PlanDay] {
        switch self {
        case .sessions(let entries, _), .rest(let entries, _): entries
        case .uncovered: []
        }
    }

    /// The sessions of the date, in order: its entries without the rest entry.
    public var sessions: [PlanDay] {
        entries.filter { !$0.isRest }
    }

    /// The week the date's entries belong to, when the plan covers the date.
    public var week: PlanWeek? {
        switch self {
        case .sessions(_, let week), .rest(_, let week): week
        case .uncovered: nil
        }
    }
}

/// What the calendar knows about one day: what was planned on it and what was recorded on it.
///
/// The two are side by side and nothing more. The server does not say which recorded workout
/// answers which planned session, so neither does this type.
public struct CalendarDay: Equatable, Sendable, Identifiable {
    /// The day.
    public let date: CivilDate
    /// What the plan holds on the day; `nil` when the athlete has no active plan.
    public let plan: PlanDayLookup?
    /// The workouts that started on the day, oldest first.
    public let activities: [HomeActivity]
    /// Whether the day is before the first one the server still holds workouts for in full. Such
    /// a day is unknown, not empty.
    public let isBeforeHistory: Bool
    /// Whether the day is the athlete's today.
    public let isToday: Bool

    /// The day's identity in a list.
    public var id: CivilDate {
        date
    }
}

extension CalendarResponse {
    /// One day out of the answer.
    ///
    /// A date outside the days read has no workouts here and reads as not covered by the plan,
    /// which says only that this answer does not hold it.
    public func day(on date: CivilDate) -> CalendarDay {
        CalendarDay(
            date: date,
            plan: planWeeks.map { PlanDayLookup(weeks: $0, on: date) },
            activities: activities.filter { $0.date == date }.map(\.activity),
            isBeforeHistory: date < historyStart,
            isToday: date == today
        )
    }

    /// Every day the answer covers, in order.
    public var days: [CalendarDay] {
        guard let span = try? CalendarSpan(first: first, last: last) else {
            // The server echoes the span it was asked for and refuses an invalid one, so an
            // answer whose ends are out of order covers no day.
            return []
        }
        return span.days.map { day(on: $0) }
    }
}
