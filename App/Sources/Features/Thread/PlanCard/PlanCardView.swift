// ABOUTME: The plan card of a reply: the goal race, the season and its phases, then the fortnight the plan holds.
// ABOUTME: One opaque Boreal card; every word is the plan's own or the catalogue's, and the card derives no figure.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import SwiftUI

/// The saved plan as the agent's reply shows it (canvas D3).
///
/// The server projects the card from the plan it saved, never from the agent's prose, so the card
/// states what is stored. A coach's draft and the athlete a coach's thread is about travel with the
/// block but change nothing here: the draft's controls belong to the coach's screens.
struct PlanCardView: View {
    let plan: PlanCard
    @Environment(\.locale) private var locale
    @State private var evidence: EvidenceTopic?

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.smMd) {
            header
            if !plan.races.isEmpty {
                Hairline()
                races
            }
            if plan.flavour != nil || !plan.phases.isEmpty {
                Hairline()
                season
            }
            ForEach(Array(plan.weeks.enumerated()), id: \.offset) { index, week in
                Hairline()
                PlanWeekView(plan: plan, week: week, index: index) { evidence = $0 }
            }
            if let more = PlanCardWords.moreWeeks(plan, locale: locale) {
                Hairline()
                Text(verbatim: more)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
        .padding(BorealTokens.Spacing.smPlus)
        .frame(maxWidth: .infinity, alignment: .leading)
        .borealCard()
        .accessibilityElement(children: .contain)
        .sheet(item: $evidence) { topic in
            EvidenceSheet(topic: topic)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(verbatim: PlanCardWords.title(locale: locale))
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: PlanCardWords.goalRaceLabel(locale: locale))
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
                Text(verbatim: PlanCardWords.raceLine(plan.goalRace, locale: locale))
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var races: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(verbatim: PlanCardWords.alsoRacingLabel(locale: locale))
                .borealText(.caption)
                .foregroundStyle(BorealTokens.Colors.outline)
            ForEach(Array(plan.races.enumerated()), id: \.offset) { _, race in
                Text(verbatim: PlanCardWords.raceLine(race, locale: locale))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var season: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            if let flavour = plan.flavour {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: PlanCardWords.approachLabel(locale: locale))
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.outline)
                    Text(verbatim: PlanCardWords.flavourLine(flavour, locale: locale))
                        .borealText(.callout)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                }
                .accessibilityElement(children: .combine)
            }
            if !plan.phases.isEmpty {
                phases
            }
        }
    }

    private var phases: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.xsPlus) {
            Text(
                verbatim: [PlanCardWords.seasonLabel(locale: locale), PlanCardWords.seasonRange(plan, locale: locale)]
                    .compactMap { $0 }.joined(separator: ComponentMetrics.inlineSeparator)
            )
            .borealText(.caption)
            .foregroundStyle(BorealTokens.Colors.outline)
            WrappingRow(spacing: BorealTokens.Spacing.xsPlus) {
                ForEach(Array(plan.phases.enumerated()), id: \.offset) { _, phase in
                    LabelChip(
                        PlanCardWords.phaseChip(phase, locale: locale), tone: phase.current ? .accent : .neutral,
                        spoken: PlanCardWords.phaseSpoken(phase, locale: locale))
                }
            }
            if let rhythm = plan.currentPhase.flatMap({ PlanCardWords.phaseRhythm($0, locale: locale) }) {
                Text(verbatim: rhythm)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }
}

/// One week of the card: its heading, then each date the plan holds something on.
struct PlanWeekView: View {
    let plan: PlanCard
    let week: PlanWeek
    let index: Int
    let showEvidence: (EvidenceTopic) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            heading
            ForEach(Array(PlanCardWords.entries(of: week).enumerated()), id: \.offset) { _, entries in
                if let first = entries.first {
                    PlanCardDate(
                        weekday: PlanCardWords.weekday(first.date, locale: locale),
                        day: PlanCardWords.dayNumber(first.date, locale: locale)
                    ) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { position, day in
                            PlanEntryView(day: day, showsDate: position == 0, showEvidence: showEvidence)
                        }
                    }
                    .modifier(PlanDateElement(isOne: !entries.contains { PlanEntryView.hasControls($0) }))
                }
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.small) {
            Text(verbatim: PlanCardWords.weekHeading(week, index: index, in: plan, locale: locale))
                .borealText(.caption)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            if let date = PlanCardWords.weekDate(week, index: index, in: plan, locale: locale) {
                Text(verbatim: date)
                    .borealNumber(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
            if !week.focus.isEmpty {
                Text(verbatim: week.focus)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// How a date of the card reaches VoiceOver: one element that reads every entry on it when none
/// carries a control, so a fortnight is a handful of elements rather than one per line; otherwise
/// each entry, its evidence chip and its steps stay their own elements.
private struct PlanDateElement: ViewModifier {
    let isOne: Bool

    func body(content: Content) -> some View {
        if isOne {
            content
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isStaticText)
        } else {
            content
        }
    }
}
