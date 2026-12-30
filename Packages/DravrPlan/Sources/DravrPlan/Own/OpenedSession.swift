// ABOUTME: A planned session as it is opened to be changed: the entry, the athlete's today, how far it can move and whether it is alone.
// ABOUTME: Made from the week shown or from the athlete's own plan, so Plan and Today open one sheet over the same facts.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One session of the athlete's plan, with what its sheet needs to offer a change.
///
/// ```swift
/// OpenedSession(day, in: snapshot)          // from the week shown
/// plan.opened(todaySession, on: shownDay)   // from Today, which names the session by its place
/// ```
public struct OpenedSession: Equatable, Sendable, Identifiable {
    /// The session, as the plan holds it.
    public let session: PlanDay
    /// The athlete's civil date. A session before it is only read.
    public let today: CivilDate
    /// The last day of the plan's last week, the furthest a session moves to.
    public let lastDay: CivilDate
    /// Whether its date holds another session. The server keeps a date's last one, so only then can
    /// this one be removed.
    public let sharesItsDate: Bool

    /// The session's identity in the plan: its place.
    public var id: SessionAddress {
        session.address
    }

    /// Opens `session` from the week `snapshot` shows.
    public init(_ session: PlanDay, in snapshot: PlanSnapshot) {
        self.session = session
        today = snapshot.today
        lastDay = snapshot.paging.latest.adding(days: WeekPaging.daysPerWeek - 1)
        sharesItsDate =
            session.date.civil.map { DayPlan(snapshot.calendar.day(on: $0)).sessions.count > 1 } ?? false
    }

    fileprivate init(_ session: PlanDay, on date: CivilDate, of card: PlanCard, today: CivilDate) {
        self.session = session
        self.today = today
        lastDay = card.lastWeekShown(from: today).adding(days: WeekPaging.daysPerWeek - 1)
        sharesItsDate = PlanDayLookup(weeks: card.weeks, on: date).sessions.count > 1
    }
}

extension OwnPlan {
    /// Opens the session Today shows on `date`, or `nil` when the plan holds another one at its place:
    /// it changed since Today was read.
    public func opened(_ shown: TodaySession, on date: CivilDate) -> OpenedSession? {
        guard let live,
            let held = sessions(on: date).first(where: { $0.address.position == shown.position }),
            !held.isRest, held.workout == shown.title, held.sport == shown.sport
        else {
            return nil
        }
        return OpenedSession(held, on: date, of: live, today: today)
    }
}
