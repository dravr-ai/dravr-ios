// ABOUTME: The Week view of the sheet: Monday to Sunday around the athlete's today, planned and recorded per day.
// ABOUTME: Days are the server's civil dates, worded in UTC so the phone's zone never shifts a weekday.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The week holding the athlete's today.
struct WeekPane: View {
    let snapshot: PlanSnapshot
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            SectionHeader(
                PlanWords.resolve(
                    L10n.Companion.Today.Week.title(range: PlanFormat.span(snapshot.weekSpan, locale: locale)),
                    locale: locale))
            if let focus = snapshot.currentWeek?.focus, !focus.isEmpty {
                Text(verbatim: focus)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .padding(.horizontal, BorealTokens.Spacing.extraSmall)
            }
        }
        if let note = PlanWords.note(for: snapshot.weekPlan) {
            StatusLine(PlanWords.resolve(note, locale: locale), tone: .neutral)
        }
        VStack(spacing: 0) {
            let week = snapshot.week
            ForEach(Array(week.enumerated()), id: \.element.id) { index, day in
                row(day)
                if index < week.count - 1, !day.isToday, !week[index + 1].isToday {
                    Hairline()
                }
            }
        }
    }

    /// A day's row: its date, its sessions and what was recorded on it. It marks nothing done,
    /// as the strip does not: the server does not say which workout answers which session.
    private func row(_ day: CalendarDay) -> WeekDayRow {
        let recorded = day.activities.map { PlanWords.activityLine($0, locale: locale) }
        let history = PlanWords.historyNote(day).map { PlanWords.resolve($0, locale: locale) }
        return WeekDayRow(
            weekday: PlanFormat.date(day.date, .dateTime.weekday(.abbreviated), locale: locale),
            day: PlanFormat.date(day.date, .dateTime.day(), locale: locale),
            spokenDate: PlanFormat.date(day.date, .dateTime.weekday(.wide).day().month(.wide), locale: locale),
            todayLabel: day.isToday ? PlanWords.resolve(L10n.Companion.Thread.dayToday, locale: locale) : nil,
            lines: lines(DayPlan(day)),
            details: recorded + [history].compactMap { $0 })
    }

    /// One line per session, its length after its title in the lighter ink; the muted word for a
    /// day with none, unless the week's own line above already says why the week is empty.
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
