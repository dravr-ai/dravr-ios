// ABOUTME: The athlete's Plan tab, and the Week view of a coach's sheet: the week read and kept current, a session of it opened, and the line saying what the last edit did.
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
    @State private var opened: PlanDay?

    var body: some View {
        Group {
            if let snapshot = store.snapshot {
                PlanEditLine(edits: edits)
                WeekPane(
                    snapshot: snapshot, asked: week, isFailure: store.state.isFailure, page: { week = $0 },
                    open: { session in
                        edits.forgetRefusal()
                        opened = session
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
        .sheet(item: $opened) { session in
            if let snapshot = store.snapshot {
                SessionSheet(session: session, snapshot: snapshot, edits: edits)
            }
        }
        // Each edit is a different answer of the server, its undo included.
        .onChange(of: edits.plan) {
            Task { await store.refresh() }
            Task { await today.refresh() }
        }
        .task(id: week) { await store.show(week: week) }
        .task(id: store.timeZone) { await store.followMidnight() }
        .task { await store.follow([UIApplication.willEnterForegroundNotification]) }
    }
}

/// What the last edit did, with « Annuler » when it can be put back, or that the plan changed under it.
private struct PlanEditLine: View {
    let edits: OwnPlanModel
    @Environment(\.locale) private var locale

    var body: some View {
        if let change = edits.change {
            HStack(spacing: BorealTokens.Spacing.small) {
                StatusLine(OwnPlanWords.change(change, locale: locale), tone: .success)
                Spacer(minLength: 0)
                if edits.canUndo {
                    Button(String(localized: L10n.Plan.SelfStrings.undo)) {
                        Task { await edits.undoLast() }
                    }
                    .buttonStyle(BorealPillButtonStyle(.neutral))
                }
            }
        }
        if edits.refusal == .planChanged {
            StatusLine(String(localized: L10n.Plan.Editor.sessionMoved), tone: .warning)
        } else if edits.hasFailedUndo {
            StatusLine(String(localized: L10n.Plan.SelfStrings.undoFailed), tone: .error)
        }
    }
}
