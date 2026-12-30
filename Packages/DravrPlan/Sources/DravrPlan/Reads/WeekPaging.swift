// ABOUTME: How far the Week view pages: back to the week the server's workout history starts in, on to the plan's last week.
// ABOUTME: Read from the season and the calendar a snapshot holds; the same bounds the web's week strip pages between.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The weeks the Week view can show, each named by its Monday.
///
/// Back, the view stops at the week holding the first day the server keeps workouts for: before
/// it, a day's recorded side is unknown, never empty. Forward, it stops at the plan's last week,
/// or at the week holding today for an athlete with no plan, whose later weeks hold nothing yet.
///
/// ```swift
/// let paging = snapshot.paging
/// paging.previous(of: snapshot.weekSpan.first)    // the Monday before, or nil at the history's start
/// ```
public struct WeekPaging: Equatable, Sendable {
    /// The Monday of the week holding the athlete's today.
    public let thisWeek: CivilDate
    /// The Monday of the earliest week the view shows.
    public let earliest: CivilDate
    /// The Monday of the latest week the view shows.
    public let latest: CivilDate

    /// The days from one Monday to the next.
    static let daysPerWeek = 7

    /// Creates the bounds; `earliest` and `latest` are read as the Mondays of their weeks, and
    /// neither is ever on the far side of this week.
    public init(thisWeek: CivilDate, earliest: CivilDate, latest: CivilDate) {
        self.thisWeek = thisWeek.mondayOfWeek
        self.earliest = min(earliest.mondayOfWeek, self.thisWeek)
        self.latest = max(latest.mondayOfWeek, self.thisWeek)
    }

    /// The Monday of the week before the one starting on `monday`, or `nil` when that week is
    /// the earliest or before it.
    public func previous(of monday: CivilDate) -> CivilDate? {
        monday > earliest ? monday.adding(days: -Self.daysPerWeek) : nil
    }

    /// The Monday of the week after the one starting on `monday`, or `nil` when that week is the
    /// latest or after it.
    public func next(of monday: CivilDate) -> CivilDate? {
        monday < latest ? monday.adding(days: Self.daysPerWeek) : nil
    }

    /// The week, by its Monday, the view shows for `asked`: the week holding today for `nil`.
    public func week(_ asked: CivilDate?) -> CivilDate {
        asked?.mondayOfWeek ?? thisWeek
    }
}

extension PlanSnapshot {
    /// How far the Week view pages from what this snapshot holds: the history's start from the
    /// calendar, the plan's last week from the season.
    public var paging: WeekPaging {
        let thisWeek = today.mondayOfWeek
        let latest = season.map { $0.lastWeekShown(from: today) } ?? thisWeek
        return WeekPaging(thisWeek: thisWeek, earliest: calendar.historyStart, latest: latest)
    }
}

extension PlanCard {
    /// The Monday of the first week the card holds back (``weeksDeferred``): the week after the
    /// last one it shows. `nil` when it holds none back, or its last week's Monday is not a day.
    ///
    /// The plan writes its weeks one after the other, so the weeks it holds back follow the last
    /// one shown; the calendar read of that Monday answers what the plan holds on it.
    public var firstDeferredWeek: CivilDate? {
        guard weeksDeferred > 0, let last = weeks.last?.weekStart.civil else {
            return nil
        }
        return last.mondayOfWeek.adding(days: WeekPaging.daysPerWeek)
    }

    /// The Monday of the last week a plan is shown to on `today`: its own last week, and next week at
    /// least.
    func lastWeekShown(from today: CivilDate) -> CivilDate {
        let nextWeek = today.mondayOfWeek.adding(days: WeekPaging.daysPerWeek)
        return max(nextWeek, lastWeek ?? nextWeek)
    }

    /// The Monday of the plan's last week: its last written week, counted on from the card's last
    /// week by the weeks it holds back, or the week holding the season's last day when that is
    /// later. `nil` when the card states neither.
    var lastWeek: CivilDate? {
        let heldBack = WeekPaging.daysPerWeek * weeksDeferred
        let written = weeks.last?.weekStart.civil.map { $0.mondayOfWeek.adding(days: heldBack) }
        // `season_end` is the day after the season's last day.
        let seasonLast = seasonEnd?.civil.map { $0.adding(days: -1).mondayOfWeek }
        return [written, seasonLast].compactMap { $0 }.max()
    }
}
