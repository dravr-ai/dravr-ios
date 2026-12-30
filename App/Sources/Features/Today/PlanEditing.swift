// ABOUTME: What the pages that open a planned session share: its sheet, the reads that follow an edit, and the line saying what the edit did.
// ABOUTME: Plan and Today both use it, so a session opens, changes and is put back the same way on either.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

extension View {
    /// Presents the session opened over this page, and reads the week and Today again after each edit,
    /// its undo included, since both draw the session it changed.
    func planEditing(
        _ opened: Binding<OpenedSession?>, edits: OwnPlanModel, plan: PlanStore, today: TodayStore
    ) -> some View {
        sheet(item: opened) { SessionSheet($0, edits: edits) }
            .onChange(of: edits.revision) {
                Task { await plan.refresh() }
                Task { await today.refresh() }
            }
    }
}

/// What the last edit did, with « Annuler » when it can be put back, or that the plan changed under it.
struct PlanEditLine: View {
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
