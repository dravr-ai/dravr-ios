// ABOUTME: What one day shows on every Today surface: no plan, a day the plan says nothing about, rest, or sessions.
// ABOUTME: The one reading the strip, the Today view and the week rows share, so the three never word a day differently.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The planned side of one calendar day, as the Today surfaces show it.
///
/// ``PlanDayLookup`` keeps the rest entry beside a day's sessions because a plan route addresses
/// entries by position. A surface that shows the day lists the sessions only, so this drops the
/// rest entry and keeps the three answers apart that a person must never confuse: a day the plan
/// keeps free, a day it says nothing about, and an athlete with no plan at all.
///
/// ```swift
/// switch DayPlan(snapshot.week[0]) {
/// case .sessions(let sessions): sessions.map(\.workout)
/// case .rest, .uncovered, .noPlan: []
/// }
/// ```
public enum DayPlan: Equatable, Sendable {
    /// The athlete has no active plan.
    case noPlan
    /// The plan says nothing about the day. Never shown as rest, because the plan did not say rest.
    case uncovered
    /// The plan keeps the day free.
    case rest
    /// The day's sessions in the order they are done; never empty.
    case sessions([PlanDay])

    /// Reads the planned side of `day`.
    public init(_ day: CalendarDay) {
        switch day.plan {
        case nil:
            self = .noPlan
        case .uncovered?:
            self = .uncovered
        case .rest?:
            self = .rest
        case .sessions?:
            self = .sessions(day.plan?.sessions ?? [])
        }
    }

    /// The sessions of the day; none unless the day holds some.
    public var sessions: [PlanDay] {
        if case .sessions(let sessions) = self {
            return sessions
        }
        return []
    }
}

/// What the plan says about the seven days of the week shown.
public enum WeekPlan: Equatable, Sendable {
    /// The athlete has no active plan.
    case noPlan
    /// There is a plan, and it says nothing about any day of the week.
    case silent
    /// The plan holds an entry, a session or rest, on at least one day of the week.
    case covered
}

extension PlanSnapshot {
    /// What the plan says about the week shown, read from the same days ``week`` lists.
    public var weekPlan: WeekPlan {
        guard calendar.planWeeks != nil else {
            return .noPlan
        }
        let isCovered = week.contains { day in
            if case .uncovered? = day.plan {
                return false
            }
            return day.plan != nil
        }
        return isCovered ? .covered : .silent
    }

    /// The days a week the plan does not cover lists under its one empty state: those a workout
    /// was recorded on, and today, so the week still shows where the athlete stands in it.
    ///
    /// Seven rows holding only their dates read as a broken screen; a day with nothing planned
    /// and nothing recorded has nothing to say, and the week's empty state says why once.
    public var recordedDays: [CalendarDay] {
        week.filter { $0.isToday || !$0.activities.isEmpty }
    }
}
