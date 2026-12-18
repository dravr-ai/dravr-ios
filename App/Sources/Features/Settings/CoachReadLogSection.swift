// ABOUTME: The person's record of what their human coach read, at the foot of the coach's screen: who, when, which data.
// ABOUTME: Plain views over the read log the server keeps; a read served to an AI tool or by support says so.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The person's record of what their coach read.
struct CoachReadLogSection: View {
    let reads: Loadable<CoachReads>
    let retry: () async -> Void

    var body: some View {
        Section {
            if let log = reads.value {
                if log.reads.isEmpty {
                    Text(L10n.HumanCoach.ReadLog.empty(months: String(log.retentionMonths)))
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(log.reads.enumerated()), id: \.offset) { _, read in
                        CoachReadRow(read: read)
                    }
                }
            } else if reads.error != nil {
                FailureLine(text: L10n.HumanCoach.ReadLog.loadFailed)
                Button(String(localized: L10n.Common.retry)) {
                    Task { await retry() }
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(Text(L10n.Common.loading))
            }
        } header: {
            SectionHeader(String(localized: L10n.HumanCoach.ReadLog.title))
        } footer: {
            if let months = reads.value?.retentionMonths {
                SettingsFooter(L10n.HumanCoach.ReadLog.hint(months: String(months)))
            }
        }
        .settingsRow()
    }
}

/// One read: when, by whom, which data, and whether it left Dravr. The coach and the time share a
/// line, or the time goes under the coach at the accessibility text sizes, where one line cannot
/// hold both.
private struct CoachReadRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let read: CoachRead

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            let stacked = dynamicTypeSize.isAccessibilitySize
            let layout =
                stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(verbatim: read.coachName ?? String(localized: L10n.HumanCoach.ReadLog.formerCoach))
                    .borealText(.subheadline)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                if !stacked {
                    Spacer(minLength: BorealTokens.Spacing.small)
                }
                Text(read.readAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let dataClass = SettingsWording.readClass(read) {
                SettingsFooter(dataClass)
            }
            if read.servedToAssistant {
                line(L10n.HumanCoach.ReadLog.servedToAssistant)
            }
            if read.supportRead {
                line(L10n.HumanCoach.ReadLog.supportRead)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func line(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .borealText(.footnote)
            .foregroundStyle(BorealTokens.Colors.onSurface)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
    #Preview("Coach read log") {
        Form {
            CoachReadLogSection(reads: Loadable<CoachReads>(), retry: {})
        }
        .settingsForm()
    }
#endif
