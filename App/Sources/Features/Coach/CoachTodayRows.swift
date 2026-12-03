// ABOUTME: The rows of the coach's Aujourd'hui: an athlete who needs the coach now, and a proposal with Valider / Garder.
// ABOUTME: Plain views over the digest's values; the screen owns the model and hands each row its actions.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import SwiftUI

/// An athlete who reported pain, illness or a pause, which the server told the coach at once:
/// what they reported and when. The whole row opens the athlete.
struct AlertedAthleteRow: View {
    let athlete: AlertedAthlete
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The share of the error colour the row is washed with, the canvas's `--wash-alert`.
    private static var washShare: Double { 0.08 }

    var body: some View {
        Button(action: open) {
            HStack(spacing: BorealTokens.Spacing.smMd) {
                if !dynamicTypeSize.isAccessibilitySize {
                    BorealAvatar(.initials(Initial.of(athlete.name)), size: .list)
                }
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    Text(verbatim: athlete.name)
                        .borealText(.callout)
                        .fontWeight(BorealTokens.Weight.semibold)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                    StatusLine(CoachWording.alerted(athlete), tone: .error)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, BorealTokens.Spacing.smMd)
            .padding(.leading, BorealTokens.Spacing.smMd)
            .padding(.trailing, BorealTokens.Spacing.small)
            .frame(minHeight: Self.minimumHeight)
            .background(
                BorealTokens.Colors.error.opacity(Self.washShare),
                in: RoundedRectangle(cornerRadius: BorealTokens.Radius.extraExtraLarge, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The canvas's 64 pt row.
    private static var minimumHeight: CGFloat { 64 }
}

/// One athlete's proposal: who, why, what changes, and the coach's two answers.
struct DecisionRow: View {
    let decision: DigestDecision
    let isDeciding: Bool
    /// What became of the last call on this athlete, when it failed: the row says why under its buttons.
    let note: DecisionNote?
    let decide: (DigestCall) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                heading
                ForEach(decision.dates, id: \.date) { date in
                    Text(verbatim: CoachWording.proposal(date))
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BorealTokens.Spacing.small) { buttons }
                VStack(spacing: BorealTokens.Spacing.small) { buttons }
            }
            .environment(\.isEnabled, !isDeciding)
            if let note {
                let worded = CoachWording.note(note)
                StatusLine(worded.text, tone: worded.isFailure ? .error : .success)
            }
        }
        .padding(.horizontal, BorealTokens.Spacing.extraSmall)
        .padding(.top, BorealTokens.Spacing.smMd)
        .padding(.bottom, BorealTokens.Spacing.smMd)
    }

    /// « Léa · Fatigue : allège un peu · nuit 5 h 40, Garmin »: the name, then the server's evidence.
    ///
    /// The two runs are one attributed string, so the line wraps as one sentence and no
    /// interpolated `Text` literal ("%@%@") reaches the string catalog as a key.
    private var heading: some View {
        var line = AttributedString(decision.name)
        line.font = BorealTextStyle.subheadline.font.weight(BorealTokens.Weight.semibold)
        line.foregroundColor = BorealTokens.Colors.onSurface
        if let evidence = decision.evidence, !evidence.isEmpty {
            var rest = AttributedString(ComponentMetrics.inlineSeparator + evidence)
            rest.foregroundColor = BorealTokens.Colors.onSurfaceVariant
            line.append(rest)
        }
        return Text(line).borealText(.subheadline)
    }

    @ViewBuilder private var buttons: some View {
        // The label takes the width, so the two pills share the row equally as in the canvas.
        Button {
            decide(.validate)
        } label: {
            Text(verbatim: decision.validateLabel).frame(maxWidth: .infinity)
        }
        .buttonStyle(BorealPillButtonStyle(.tonal))
        Button {
            decide(.keep)
        } label: {
            Text(verbatim: decision.keepLabel).frame(maxWidth: .infinity)
        }
        .buttonStyle(BorealPillButtonStyle(.neutral))
    }
}

#Preview("Rows") {
    VStack(spacing: BorealTokens.Spacing.medium) {
        AlertedAthleteRow(
            athlete: AlertedAthlete(
                athleteUserID: "preview", name: "Inès", report: "Douleur forte · plan en pause", alertedAt: .now)
        ) {}
    }
    .padding()
    .background(BorealTokens.Colors.surface)
}

#Preview("Decisions") {
    // A decision as the digest sends it: the model has no initializer of its own, so the preview
    // decodes the server's shape, and a body that did not decode would draw no row.
    let body = #"""
        {"athlete_user_id": "lea", "name": "Léa", "check_in": "fatigue",
         "evidence": "Fatigue : allège un peu · nuit 5 h 40, Garmin",
         "validate_label": "Valider 3 × 8", "keep_label": "Garder 4 × 8", "decide_by": "2026-11-26T14:00:00Z",
         "dates": [{"date": "2026-11-26", "today": true, "planned": "4 × 8", "proposed": "3 × 8"},
                   {"date": "2026-11-28", "today": false, "planned": "1 h 30", "proposed": "1 h 15"}]}
        """#
    let decision = try? WireCoding.makeDecoder().decode(DigestDecision.self, from: Data(body.utf8))
    VStack(spacing: BorealTokens.Spacing.medium) {
        if let decision {
            DecisionRow(decision: decision, isDeciding: false, note: nil) { _ in }
            DecisionRow(decision: decision, isDeciding: false, note: .conflict(name: "Léa")) { _ in }
        }
    }
    .padding()
    .background(BorealTokens.Colors.surface)
}
