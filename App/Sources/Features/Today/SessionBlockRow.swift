// ABOUTME: One block of a session's structure as a row: a step, or a set of steps under its repeat count.
// ABOUTME: The one drawing of a session's steps, on the Today sheet and in the plan card of a reply.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// One block of a session's structure as a row: a step, or a set under its count.
struct SessionBlockRow: View {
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
