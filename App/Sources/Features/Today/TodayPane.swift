// ABOUTME: The Today view of the sheet: the day's timeline (recorded, then planned), then each planned session with its steps.
// ABOUTME: Recorded and planned sit side by side; the server does not say which workout answers which session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The athlete's today, as the last plan read holds it.
struct TodayPane: View {
    let snapshot: PlanSnapshot
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let day = snapshot.todayDay
        let plan = DayPlan(day)
        let hasTimeline = !day.activities.isEmpty || !plan.sessions.isEmpty
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.medium) {
            if hasTimeline {
                timeline(day.activities, plan.sessions)
            }
            if let note = PlanWords.note(for: plan) {
                StatusLine(PlanWords.resolve(note, locale: locale), tone: .neutral)
            }
            ForEach(plan.sessions) { session in
                SessionSection(
                    title: session.workout, detail: PlanWords.detail(session, locale: locale),
                    showsLeadingRule: hasTimeline
                ) {
                    ForEach(Array(session.blocks.enumerated()), id: \.offset) { _, block in
                        BlockRow(block: block)
                    }
                }
            }
        }
    }

    /// What was recorded today, each under a check with its start time, then each planned session
    /// under a hollow ring. The server sends no time of day for a session, so its time column is empty.
    ///
    /// LIMITATION(registre#1891): a start time is formatted in the device's zone, the only one the
    /// app knows, while the server files the workout under the day of the account's zone.
    private func timeline(_ activities: [HomeActivity], _ sessions: [PlanDay]) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.smMd) {
            ForEach(activities) { activity in
                TimelineRow(
                    PlanWords.activityLine(activity, locale: locale),
                    time: PlanWords.startTime(activity, locale: locale, timeZone: timeZone),
                    accessibilityLabel: PlanWords.doneSentence(activity, locale: locale))
            }
            ForEach(sessions) { session in
                TimelineRow(
                    session.workout, time: nil, state: .upcoming,
                    accessibilityLabel: PlanWords.upcomingSentence(session, locale: locale))
            }
        }
    }
}

/// One block of a session's structure as a row: a step, or a set under its count.
private struct BlockRow: View {
    let block: SessionBlock
    @Environment(\.locale) private var locale

    var body: some View {
        switch block {
        case .single(let step):
            MetricRow(step.label, value: PlanWords.figure(step, locale: locale), detail: step.note)
        case .set(let repeats, let steps):
            if let first = steps.first {
                MetricRow(
                    PlanWords.resolve(
                        L10n.Companion.Today.stepRepeat(count: repeats, step: first.label), locale: locale),
                    value: PlanWords.figure(first, locale: locale),
                    detail: setDetail(first: first, rest: steps.dropFirst()), isEmphasised: true)
            }
        }
    }

    /// Under a set's first step: its note, then each other step of the set on its own line.
    private func setDetail(first: PlanStep, rest: ArraySlice<PlanStep>) -> String {
        ([first.note].compactMap { $0 } + rest.map { PlanWords.stepLine($0, locale: locale) })
            .joined(separator: "\n")
    }
}
