// ABOUTME: The summary atop the athlete's coach screen: what the coach sees, what their AI tools read, what is not shared.
// ABOUTME: A plain view over CoachSharingSummary; every sentence is the catalogue's, resolved in the view's locale.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// What the coach and the coach's AI tools get right now, one short sentence per recipient, under
/// the group it holds for. VoiceOver reads each sentence as its own element, after the header.
struct CoachSharingSummarySection: View {
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let summary: CoachSharingSummary
    let coach: String
    let group: String

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                ForEach(SettingsWording.summary(summary, coach: coach, locale: locale)) { line in
                    // The symbol only repeats the sentence, so at the accessibility text sizes,
                    // where it would take a column the sentence needs, the sentence stands alone.
                    if dynamicTypeSize.isAccessibilitySize {
                        sentence(line)
                    } else {
                        Label {
                            sentence(line)
                        } icon: {
                            Image(systemName: line.symbol)
                                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                                .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.vertical, BorealTokens.Spacing.extraSmall)
        } header: {
            SectionHeader(String(localized: L10n.HumanCoach.SharingScreen.summaryTitle(group: group)))
        }
        .settingsRow()
    }

    private func sentence(_ line: CoachSummaryLine) -> some View {
        Text(verbatim: line.text)
            .borealText(.subheadline)
            .foregroundStyle(BorealTokens.Colors.onSurface)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
    #Preview("Coach sharing summary") {
        Form {
            CoachSharingSummarySection(
                summary: CoachSharingSummary(
                    isSharing: true, seen: [.training, .plan, .messages], readByTools: [.training, .plan],
                    told: [.missedSessions], withheld: [.wellness, .healthRecords]),
                coach: "Marc", group: "Tri — longue distance")
            CoachSharingSummarySection(
                summary: CoachSharingSummary(isSharing: false, seen: [], readByTools: [], told: [], withheld: []),
                coach: "Marc", group: "Tri — longue distance")
        }
        .settingsForm()
    }
#endif
