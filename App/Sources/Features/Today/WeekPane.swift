// ABOUTME: The Week view of the sheet: one Monday-to-Sunday week, planned and recorded per day, paged a week at a time.
// ABOUTME: Days are the server's civil dates, worded in UTC so the phone's zone never shifts a weekday.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The week asked for: its heading with the way to the weeks around it, then its days.
///
/// The heading is the asked week's from the first tap, while its days are read; the days held
/// until then belong to another week and are not shown under it.
struct WeekPane: View {
    let snapshot: PlanSnapshot
    /// The Monday of the week asked for; `nil` for the week holding today.
    let asked: CivilDate?
    /// Whether the last read failed.
    let isFailure: Bool
    /// Shows the week starting on a Monday; `nil` for the week holding today.
    let page: (CivilDate?) -> Void
    /// Opens a planned session.
    let open: (PlanDay) -> Void
    let retry: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let paging = snapshot.paging
        let monday = paging.week(asked)
        let isShown = snapshot.weekSpan.first == monday
        WeekHeader(
            title: PlanWords.weekTitle(.week(containing: monday), today: snapshot.today, locale: locale),
            notes: isShown ? notes : [],
            previous: step(L10n.Home.Calendar.previousWeek, to: paging.previous(of: monday), paging),
            next: step(L10n.Home.Calendar.nextWeek, to: paging.next(of: monday), paging),
            thisWeek: monday == paging.thisWeek ? nil : backToThisWeek)
        if isShown {
            if isFailure {
                StatusLine(PlanWords.resolve(L10n.Companion.Today.loadFailed, locale: locale), tone: .warning)
            }
            days
        } else if isFailure {
            ContentState(
                .failure, symbol: "calendar.badge.exclamationmark",
                title: PlanWords.resolve(L10n.Companion.Today.loadFailed, locale: locale)
            ) {
                Button(PlanWords.resolve(L10n.Common.retry, locale: locale), action: retry)
            }
        } else {
            LoadingState(PlanWords.resolve(L10n.Common.loading, locale: locale))
        }
    }

    /// The control to the week starting on `monday`, disabled at the end of the pages; the week
    /// holding today is asked for as such, so it follows the athlete's midnight.
    private func step(_ label: LocalizedStringResource, to monday: CivilDate?, _ paging: WeekPaging)
        -> WeekHeader.Step
    {
        let page = page
        return WeekHeader.Step(
            PlanWords.resolve(label, locale: locale),
            action: monday.map { monday in { page(monday == paging.thisWeek ? nil : monday) } })
    }

    /// The control back to the week holding today, once the view has paged away from it.
    private var backToThisWeek: WeekHeader.Step {
        let page = page
        return WeekHeader.Step(PlanWords.resolve(L10n.Companion.Today.Week.showThisWeek, locale: locale)) {
            page(nil)
        }
    }

    /// The plan's focus for the week, then, once, that the history does not reach all its days.
    private var notes: [String] {
        let focus = snapshot.planWeek.map(\.focus).flatMap { $0.isEmpty ? nil : $0 }
        return [focus, PlanWords.historyLine(snapshot, locale: locale)].compactMap { $0 }
    }

    /// Every day of a week the plan covers; for one it does not, its one empty state, then only
    /// the days that hold a recorded workout, and today.
    @ViewBuilder private var days: some View {
        if let empty = PlanWords.emptyWeek(snapshot.weekPlan) {
            ContentState(
                .empty, symbol: snapshot.weekPlan == .noPlan ? "calendar.badge.plus" : "calendar",
                title: PlanWords.resolve(empty.title, locale: locale),
                message: PlanWords.resolve(empty.message, locale: locale))
            rows(snapshot.recordedDays, row: recordedRow)
        } else {
            rows(snapshot.week, row: plannedRow)
        }
    }

    private func rows(_ days: [CalendarDay], row: @escaping (CalendarDay) -> WeekDayRow) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                row(day)
                if index < days.count - 1, !day.isToday, !days[index + 1].isToday {
                    Hairline()
                }
            }
        }
    }

    /// A day of a covered week: its sessions, and what was recorded on it. It marks nothing done,
    /// as the strip does not: the server does not say which workout answers which session.
    private func plannedRow(_ day: CalendarDay) -> WeekDayRow {
        let plan = DayPlan(day)
        let sessions = plan.sessions
        return row(
            day, lines: lines(plan), details: day.activities.map { PlanWords.activityLine($0, locale: locale) },
            open: { index in open(sessions[index]) })
    }

    /// A day of a week the plan does not cover: what was recorded on it is the day's content, and
    /// today, listed with nothing recorded, says so.
    private func recordedRow(_ day: CalendarDay) -> WeekDayRow {
        let recorded = day.activities.map {
            WeekDayRow.Line(title: $0.name, suffix: PlanFormat.duration(seconds: $0.durationSeconds, locale: locale))
        }
        let nothing = WeekDayRow.Line(PlanWords.resolve(PlanWords.nothingRecorded, locale: locale), isMuted: true)
        return row(day, lines: recorded.isEmpty ? [nothing] : recorded, details: [])
    }

    private func row(
        _ day: CalendarDay, lines: [WeekDayRow.Line], details: [String], open: ((Int) -> Void)? = nil
    ) -> WeekDayRow {
        WeekDayRow(
            weekday: PlanFormat.date(day.date, .dateTime.weekday(.abbreviated), locale: locale),
            day: PlanFormat.date(day.date, .dateTime.day(), locale: locale),
            spokenDate: PlanFormat.date(day.date, .dateTime.weekday(.wide).day().month(.wide), locale: locale),
            todayLabel: day.isToday ? PlanWords.resolve(L10n.Companion.Thread.dayToday, locale: locale) : nil,
            lines: lines, details: details, open: open)
    }

    /// One line per session, its length after its title in the lighter ink; the muted word for a
    /// day the plan keeps free or says nothing about.
    private func lines(_ plan: DayPlan) -> [WeekDayRow.Line] {
        if case .sessions(let sessions) = plan {
            return sessions.map { WeekDayRow.Line(title: $0.workout, suffix: PlanWords.length($0, locale: locale)) }
        }
        guard let note = PlanWords.dayNote(plan, in: snapshot.weekPlan) else {
            return []
        }
        return [WeekDayRow.Line(PlanWords.resolve(note, locale: locale), isMuted: true)]
    }
}
