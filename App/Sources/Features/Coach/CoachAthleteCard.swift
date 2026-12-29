// ABOUTME: The card under the strip: one athlete, what waits on the coach about them, how their training stands, and what the coach can do.
// ABOUTME: A calm athlete has the same card without a reason: their form, their last session and their place in the plan.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// What one athlete's card shows.
struct CoachCardContent {
    let id: String
    let name: String
    let athlete: RosterAthlete?
    var alert: AlertedAthlete?
    var decision: DigestDecision?
    var reasons: [AttentionReason] = []

    /// A card for an athlete who needs the coach.
    init(_ item: CoachQueueItem) {
        id = item.id
        name = item.name
        athlete = item.athlete
        alert = item.alert
        decision = item.decision
        reasons = item.reasons
    }

    /// A card for an athlete with nothing waiting on the coach.
    init(calm athlete: RosterAthlete) {
        id = athlete.userID
        name = athlete.name
        self.athlete = athlete
    }

    /// Whether their room opens: the server refuses the coach one of an athlete who does not share.
    var opens: Bool {
        athlete?.status.sharesWithCoach ?? true
    }
}

/// The card. Its actions come from the screen, which owns the models.
struct CoachAthleteCard: View {
    let content: CoachCardContent
    let isDeciding: Bool
    let isMarking: Bool
    /// Why the last call on this athlete did not land.
    let failure: String?
    let decide: (DigestCall, DigestDecision) -> Void
    let markHandled: (RosterAthlete) -> Void
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The most reasons a card lists when they are why the athlete is here. Beside a report or a proposal,
    /// which come first, it lists the most pressing one.
    private static let reasonLimit = 3
    /// The share of the error colour an alert's card is washed with, the canvas's `--wash-alert`.
    private static let washShare = 0.08

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.medium) {
            header
            if let alert = content.alert {
                Text(verbatim: CoachWording.alerted(alert))
                    .borealText(.headline)
                    .foregroundStyle(BorealTokens.Colors.error)
            }
            if let decision = content.decision {
                proposal(decision)
                call(on: decision)
            }
            if let failure {
                StatusLine(failure, tone: .error)
            }
            ForEach(content.reasons.prefix(isReasonAlone ? Self.reasonLimit : 1)) { reason in
                self.reason(reason)
            }
            if let training = content.athlete?.training {
                CoachTrainingFacts(training: training, plan: content.athlete?.plan)
            }
            actions
        }
        .padding(BorealTokens.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BorealTokens.Colors.error.opacity(content.alert == nil ? 0 : Self.washShare))
        .borealCard()
    }

    private var header: some View {
        HStack(spacing: BorealTokens.Spacing.smMd) {
            if !dynamicTypeSize.isAccessibilitySize {
                BorealAvatar(.initials(Initial.of(content.name)), size: .title)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: content.name)
                    .borealText(.title3)
                    .fontWeight(BorealTokens.Weight.bold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if let race = CoachReasonWording.race(content.athlete?.plan) {
                    detail(race)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Whether the server's reasons are all that waits on the coach.
    private var isReasonAlone: Bool {
        content.decision == nil && content.alert == nil
    }

    /// The coach's two answers, right under the proposal they answer.
    private func call(on decision: DigestDecision) -> some View {
        TwoPillRow(
            .init(decision.validateLabel, kind: .filled) { decide(.validate, decision) },
            .init(decision.keepLabel, kind: .neutral) { decide(.keep, decision) }
        )
        .environment(\.isEnabled, !isDeciding)
    }

    /// What Dravr proposes instead of the plan, and why.
    private func proposal(_ decision: DigestDecision) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            ForEach(decision.dates, id: \.date) { date in
                Text(verbatim: CoachWording.proposal(date))
                    .borealText(.headline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
            if let evidence = decision.evidence, !evidence.isEmpty {
                detail(evidence)
            }
            if let note = CoachWording.defaultNote(decision) {
                detail(note)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func reason(_ reason: AttentionReason) -> some View {
        if let line = CoachReasonWording.reason(reason) {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: line)
                    .borealText(isReasonAlone ? .headline : .callout)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if let evidence = CoachReasonWording.evidence(reason) {
                    detail(evidence)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var actions: some View {
        if content.opens {
            Button(action: open) {
                Text(L10n.Companion.Coach.Today.openRoom(name: content.name)).frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(content.decision == nil ? .filled : .neutral))
        }
        // Beside a report of pain or a proposal, « Traité » would read as an answer to that.
        if isReasonAlone, let athlete = content.athlete, !content.reasons.isEmpty {
            Button {
                markHandled(athlete)
            } label: {
                Text(L10n.CoachHome.Action.treated).frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.neutral))
            .environment(\.isEnabled, !isMarking)
        }
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text)
            .borealText(.footnote)
            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// How an athlete's training stands: form, last session, and today's place in the plan.
struct CoachTrainingFacts: View {
    let training: RosterTraining
    let plan: RosterPlan?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.small))
            : AnyLayout(HStackLayout(alignment: .top, spacing: BorealTokens.Spacing.medium))
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            layout {
                if let form = CoachReasonWording.form(training) {
                    fact(L10n.CoachHome.Detail.form, form)
                }
                if let last = CoachReasonWording.lastActivity(training) {
                    fact(L10n.CoachHome.Roster.Col.last, last)
                }
            }
            if let place = CoachReasonWording.place(plan) {
                Text(verbatim: place)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    private func fact(_ label: LocalizedStringResource, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            Text(verbatim: value)
                .borealText(.callout)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Calm") {
    CoachTrainingFacts(
        training: RosterTraining(
            form: RosterForm(band: "balanced", asOf: "2026-12-28"), daysSinceLastActivity: 1, isStale: false),
        plan: RosterPlan(phase: "base", week: 3, weeksTotal: 25, goalRace: nil)
    )
    .padding()
    .background(BorealTokens.Colors.surface)
}
