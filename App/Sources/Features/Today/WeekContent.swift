// ABOUTME: The athlete's Plan tab, and the Week view of a coach's sheet: the week read and kept current, a session of it opened, and an edit to it said above it.
// ABOUTME: An edit lands on the live plan at once, so the week and Today are both read again after it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI
import UIKit

/// A week of the person's plan. The week asked for is read when the view opens and each time the
/// athlete pages, and kept current while it is on screen: at the athlete's midnight, and when the
/// app returns to the foreground.
struct WeekContent: View {
    let store: PlanStore
    /// The person's Today, read again after an edit, since the day's session may be the one edited.
    let today: TodayStore
    let edits: OwnPlanModel
    /// The Monday of the week shown; `nil` for the week holding today.
    @Binding var week: CivilDate?
    /// The session opened over the week.
    @State private var opened: OpenedSession?

    var body: some View {
        // One view, not a group: a sheet and a read are attached to it once.
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
            if let snapshot = store.snapshot {
                PlanEditLine(edits: edits)
                WeekPane(
                    snapshot: snapshot, asked: week, isFailure: store.state.isFailure, page: { week = $0 },
                    open: { session in
                        edits.forgetRefusal()
                        opened = OpenedSession(session, in: snapshot)
                    },
                    retry: { Task { await store.refresh() } })
            } else if store.state.isFailure {
                ContentState(
                    .failure, symbol: "calendar.badge.exclamationmark",
                    title: String(localized: L10n.Companion.Today.loadFailed)
                ) {
                    Button(String(localized: L10n.Common.retry)) {
                        Task { await store.refresh() }
                    }
                }
            } else {
                LoadingState(String(localized: L10n.Common.loading))
            }
        }
        .planEditing($opened, edits: edits, plan: store, today: today)
        .task(id: week) { await store.show(week: week) }
        .task(id: store.timeZone) { await store.followMidnight() }
        .task { await store.follow([UIApplication.willEnterForegroundNotification]) }
    }
}
