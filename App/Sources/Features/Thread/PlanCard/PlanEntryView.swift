// ABOUTME: One entry of a plan card's date: the session, its marks as chips, its steps, its fuel.
// ABOUTME: An evidence chip opens the sheet that says what the evidence rests on; the steps fold under a disclosure.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// What the evidence sheet is about: the chip the person tapped.
struct EvidenceTopic: Identifiable {
    let evidence: DayEvidence

    var id: String {
        evidence.kind.rawValue
    }
}

/// An entry of the card: a session or a rest day, with what the plan says about it.
struct PlanEntryView: View {
    let day: PlanDay
    /// Whether the entry says its date aloud: the first of its date.
    let showsDate: Bool
    let showEvidence: (EvidenceTopic) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        PlanCardEntry(
            title: PlanCardWords.title(day, locale: locale), facts: facts, isRest: day.isRest,
            spoken: PlanCardWords.spoken(day, showsDate: showsDate, locale: locale)
        ) {
            if !day.isRest {
                detail
            }
        }
    }

    /// The length and intensity under the title; a rest entry has none.
    private var facts: String? {
        day.isRest ? nil : PlanWords.detail(day, locale: locale)
    }

    @ViewBuilder private var detail: some View {
        let marks = PlanCardWords.marks(day, locale: locale)
        if !marks.isEmpty {
            WrappingRow(spacing: BorealTokens.Spacing.xsPlus) {
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    chip(mark)
                }
            }
        }
        if let counts = PlanCardWords.countsAs(day, locale: locale) {
            Text(verbatim: counts)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
        if !day.steps.isEmpty {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(day.blocks.enumerated()), id: \.offset) { _, block in
                        SessionBlockRow(block: block)
                    }
                }
            } label: {
                Text(verbatim: PlanWords.resolve(L10n.Companion.Today.steps, locale: locale))
                    .borealText(.footnote)
                    .fontWeight(BorealTokens.Weight.medium)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
            .tint(BorealTokens.Colors.onSurfaceVariant)
        }
        fuel
    }

    @ViewBuilder private func chip(_ mark: PlanCardMark) -> some View {
        switch mark.kind {
        case .warning:
            LabelChip(mark.text, tone: .warning)
        case .coach:
            LabelChip(mark.text)
        case .evidence(let evidence):
            LabelChipButton(mark.text) {
                showEvidence(EvidenceTopic(evidence: evidence))
            }
        }
    }

    @ViewBuilder private var fuel: some View {
        if let fueling = day.fueling {
            fuelLine(PlanCardWords.fuelLine(fueling, locale: locale))
        } else if day.fuelingWithheld != nil {
            fuelLine(PlanCardWords.fuelWithheld(locale: locale))
        }
    }

    private func fuelLine(_ text: String) -> some View {
        Text(
            "\(Text(verbatim: PlanCardWords.fuelLabel(locale: locale)).fontWeight(BorealTokens.Weight.medium)) \(text)"
        )
        .borealText(.footnote)
        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
    }
}

/// What the evidence behind a session rests on: the chip, then the studies or why there are none.
struct EvidenceSheet: View {
    let topic: EvidenceTopic
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        SheetScaffold(
            title: PlanCardWords.evidenceSheetTitle(locale: locale), onConfirm: { dismiss() },
            content: {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                    LabelChip(PlanCardWords.evidenceLabel(topic.evidence, locale: locale))
                    if let basis = PlanCardWords.evidenceBasis(topic.evidence, locale: locale) {
                        Text(verbatim: basis)
                            .borealText(.body)
                            .foregroundStyle(BorealTokens.Colors.onSurface)
                    }
                }
            }
        )
        .presentationDetents([.medium, .large])
    }
}
