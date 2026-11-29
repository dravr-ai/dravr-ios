// ABOUTME: The athlete's side of one group's human coach: who coaches, what they see, what they may do, what they read.
// ABOUTME: Read-only: the consents are changed in the group itself; this screen shows where they stand and the read log.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// One group's human coach.
struct CoachRelationshipScreen: View {
    let model: CoachRelationshipModel
    let viewerID: String

    var body: some View {
        Form {
            if let relationship = model.relationship.value, let coach = relationship.coachName(viewerID: viewerID) {
                whoSees(relationship, coach: coach)
                consents(relationship, coach: coach)
                ReadLogSection(reads: model.reads) { await model.loadReads() }
            } else if let error = model.relationship.error {
                LoadFailedRow(text: SettingsWording.failure(error, otherwise: L10n.Errors.unknown)) {
                    await model.load()
                }
            } else {
                LoadingRow()
            }
        }
        .settingsForm()
        .navigationTitle(Text(verbatim: model.relationship.value?.group.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.loadReads() }
        .refreshable {
            await model.load()
            await model.loadReads()
        }
    }

    private func whoSees(_ relationship: CoachRelationship, coach: String) -> some View {
        Section {
            CoachRowLabel(coach: coach, group: relationship.group.name)
            Text(
                relationship.sharing.consent
                    ? L10n.HumanCoach.WhoSees.sharing(coach: coach) : L10n.HumanCoach.WhoSees.notSharing(coach: coach)
            )
            .borealText(.subheadline)
            .foregroundStyle(BorealTokens.Colors.onSurface)
        }
        .settingsRow()
    }

    @ViewBuilder private func consents(_ relationship: CoachRelationship, coach: String) -> some View {
        let rows = relationship.consentRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    // The answer shown as the system's switch, held still: the person changes it
                    // in the group, where the coach's request lives, and reads it here.
                    Toggle(isOn: .constant(row.granted)) {
                        Text(SettingsWording.consent(row.kind, coach: coach))
                            .borealText(.subheadline)
                            .foregroundStyle(BorealTokens.Colors.onSurface)
                    }
                    .environment(\.isEnabled, false)
                }
            } header: {
                SectionHeader(String(localized: L10n.Delegation.coachConsentsTitle))
            } footer: {
                Text(L10n.Delegation.coachConsentsHint(coach: coach))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            .settingsRow()
        }
    }
}

/// The person's record of what their coach read.
private struct ReadLogSection: View {
    let reads: Loadable<CoachReads>
    let retry: () async -> Void

    var body: some View {
        Section {
            if let log = reads.value {
                if log.reads.isEmpty {
                    Text(L10n.HumanCoach.ReadLog.empty(months: String(log.retentionMonths)))
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                } else {
                    ForEach(Array(log.reads.enumerated()), id: \.offset) { _, read in
                        ReadRow(read: read)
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
                Text(L10n.HumanCoach.ReadLog.hint(months: String(months)))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
        .settingsRow()
    }
}

/// One read: when, by whom, which data, and whether it left Dravr.
private struct ReadRow: View {
    let read: CoachRead

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: read.coachName ?? String(localized: L10n.HumanCoach.ReadLog.formerCoach))
                    .borealText(.subheadline)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                Spacer(minLength: BorealTokens.Spacing.small)
                Text(read.readAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            if let dataClass {
                Text(dataClass)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            if read.servedToAssistant {
                Text(L10n.HumanCoach.ReadLog.servedToAssistant)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
            if read.supportRead {
                Text(L10n.HumanCoach.ReadLog.supportRead)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var dataClass: LocalizedStringResource? {
        switch CoachReadClass(read) {
        case .training: L10n.HumanCoach.ReadLog.training
        case .wellness: L10n.HumanCoach.ReadLog.wellness
        case .other: nil
        }
    }
}
