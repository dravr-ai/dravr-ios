// ABOUTME: The coach's draft card in a private lane: the dates the draft changes, « Proposer à Léa » and « Plus tard ».
// ABOUTME: Draws PlanDraftModel; what each date holds and every outcome's words come from the server and the catalogue.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrDesign
import DravrPlan
import Foundation
import SwiftUI

/// The draft card bound to its model: each button sends one decision, on the coach's tap only.
struct PlanDraftCard: View {
    let model: PlanDraftModel
    /// The athlete's name as the lane knows it, until a read of the plan names them.
    let athleteName: String

    var body: some View {
        PlanDraftCardContent(
            name: model.athleteName ?? athleteName, changes: model.changes, draftState: model.subject?.draftState,
            outcome: model.outcome, failure: model.failure, offersAnswers: model.offersAnswers,
            isWorking: model.isWorking,
            publish: { Task { await model.publish() } },
            setAside: { Task { await model.setAside() } })
    }
}

/// The card as drawn from its state, with no model of its own.
///
/// Content, not chrome: one opaque Boreal card, like the plan card a reply carries, never glass.
struct PlanDraftCardContent: View {
    let name: String
    let changes: [DraftChange]
    let draftState: DraftState?
    let outcome: PlanDraftModel.Outcome
    let failure: PlanDraftModel.Failure?
    let offersAnswers: Bool
    let isWorking: Bool
    let publish: () -> Void
    let setAside: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.smMd) {
            Text(verbatim: PlanDraftWords.title(name: name, locale: locale))
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !changes.isEmpty {
                dates
            }
            status
            if offersAnswers {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: BorealTokens.Spacing.small) { answers }
                    VStack(spacing: BorealTokens.Spacing.small) { answers }
                }
                .environment(\.isEnabled, !isWorking)
            }
        }
        .padding(BorealTokens.Spacing.smPlus)
        .frame(maxWidth: .infinity, alignment: .leading)
        .borealCard()
        .accessibilityElement(children: .contain)
    }

    private var dates: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            ForEach(changes.prefix(PlanDraftWords.datesNamed)) { change in
                Text(verbatim: PlanDraftWords.change(change, locale: locale))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let more = PlanDraftWords.moreDates(changes, locale: locale) {
                Text(verbatim: more)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// What the last decision came to, and why one failed.
    @ViewBuilder private var status: some View {
        switch outcome {
        case .none:
            EmptyView()
        case .published(let push):
            let lines = PlanDraftWords.published(push, name: name, locale: locale)
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    StatusLine(line, tone: index == 0 || PlanDraftWords.isComplete(push) ? .success : .warning)
                }
            }
        case .setAside:
            StatusLine(PlanDraftWords.setAside(name: name, locale: locale), tone: .neutral)
        case .conflict:
            let lines = PlanDraftWords.conflict(draftState, name: name, locale: locale)
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    if index == 0 {
                        StatusLine(line, tone: .warning)
                    } else {
                        Text(verbatim: line)
                            .borealText(.footnote)
                            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .consentRevoked:
            StatusLine(PlanDraftWords.consentRevoked(name: name, locale: locale), tone: .error)
        }
        if let failure {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                StatusLine(PlanDraftWords.failed(failure, name: name, locale: locale), tone: .error)
                Text(failure.error.failureMessage)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var answers: some View {
        // Each label takes the width, so the two pills share the row as the digest's do.
        Button(action: publish) {
            Text(verbatim: PlanDraftWords.publish(name: name, overwrite: outcome == .conflict, locale: locale))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(BorealPillButtonStyle(.filled))
        Button(action: setAside) {
            Text(verbatim: PlanDraftWords.later(locale: locale)).frame(maxWidth: .infinity)
        }
        .buttonStyle(BorealPillButtonStyle(.neutral))
    }
}

extension PlanDraftModel.Failure {
    /// The refusal behind the failure.
    fileprivate var error: APIError {
        switch self {
        case .publish(let error), .setAside(let error): error
        }
    }
}

#Preview("Draft card") {
    // A read as the server sends it: the models have no initializer for a whole plan, so the
    // preview decodes the server's shape, and a body that did not decode draws no card.
    let body = #"""
        {"athlete": {"user_id": "lea", "display_name": "Léa"}, "today": "2026-12-01", "live": null,
         "draft": {"goal_race": {"name": "Marathon de Montréal", "date": "2027-04-25", "discipline": "road",
                   "priority": "A"}, "phases": [], "weeks_deferred": 0,
                   "weeks": [{"week_start": "2026-11-30", "focus": "", "current": true, "days": [
                     {"date": "2026-12-02", "sport": "run", "workout": "Seuil 3 × 8 min", "intensity": "Z4",
                      "rest": false, "position": 0}]}]},
         "draft_state": {"draft_id": "d", "updated_at": "2026-12-01T08:42:00Z", "conflicts": [],
                         "season_relaid": false},
         "proposed_dates": ["2026-12-02"]}
        """#
    let read = try? WireCoding.makeDecoder().decode(SubjectPlan.self, from: Data(body.utf8))
    VStack(spacing: BorealTokens.Spacing.medium) {
        if let read {
            PlanDraftCardContent(
                name: "Léa", changes: read.changes, draftState: read.draftState, outcome: .none, failure: nil,
                offersAnswers: true, isWorking: false, publish: {}, setAside: {})
            PlanDraftCardContent(
                name: "Léa", changes: read.changes, draftState: read.draftState, outcome: .none,
                failure: .publish(.transport(.offline)), offersAnswers: true, isWorking: false, publish: {},
                setAside: {})
            PlanDraftCardContent(
                name: "Léa", changes: [], draftState: nil, outcome: .published(.notPushed(reason: "no_calendar")),
                failure: nil, offersAnswers: false, isWorking: false, publish: {}, setAside: {})
        }
    }
    .padding()
    .background(BorealTokens.Colors.surface)
}
