// ABOUTME: The athlete's side of one group's human coach: who coaches, what they see, what they may do, what they read.
// ABOUTME: Notices take an answer; sharing and the web's Sharing switches write; wellness and health records are shown.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// One group's human coach.
///
/// It writes what the web's Group info → Sharing writes: the one-time notices' answers, coach
/// sharing, and the assistant read, missed-session check and routine detection switches. The
/// notices' copy says the answer can be changed "below", which holds only while those switches
/// write. Wellness and health records stay shown and held: the web grants them in their own block,
/// which asks before a revoke.
struct CoachRelationshipScreen: View {
    let model: CoachRelationshipModel
    let viewerID: String
    /// Where the last write was given, so its confirmation or failure is said beside it.
    @State private var writtenFrom: CoachWritePlace?
    /// The value a switch was set to, shown by that switch until its write and the read after it
    /// end: the switch holds what the person asked for, disabled, rather than snapping back to
    /// what the server stored before.
    @State private var requested: RequestedSwitch?
    /// Whether a tap's write has not ended, set at the tap: the model counts a write from when its
    /// task starts, which a second tap can beat.
    @State private var isSending = false

    var body: some View {
        Form {
            if let relationship = model.relationship.value, let coach = relationship.coachName(viewerID: viewerID) {
                if let error = model.relationship.error {
                    readFailed(error)
                }
                notices(relationship, coach: coach)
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
        // The lines a write ends with are drawn where it was given, which VoiceOver may not be
        // reading: each is said aloud as it appears, in the words drawn. A stored write whose read
        // after failed changes both lines at once, and a second announcement cuts the first short,
        // so the confirmation says the failure after it in one announcement.
        .onChange(of: model.confirmation) { _, confirmed in
            if let confirmed {
                let words = SettingsWording.confirmation(confirmed)
                let readFailure = model.relationship.error.map {
                    SettingsWording.failure($0, otherwise: L10n.Errors.unknown)
                }
                announce([words.title, words.detail, readFailure].compactMap { $0 })
            }
        }
        .onChange(of: model.answering.error) { _, failure in
            if let failure {
                announce([SettingsWording.failure(failure, otherwise: L10n.Groups.consentFailed)])
            }
        }
        .onChange(of: model.relationship.error) { _, failure in
            if let failure, model.relationship.value != nil, model.confirmation == nil {
                announce([SettingsWording.failure(failure, otherwise: L10n.Errors.unknown)])
            }
        }
    }

    private func announce(_ lines: [LocalizedStringResource]) {
        AccessibilityNotification.Announcement(lines.map { String(localized: $0) }.joined(separator: " ")).post()
    }

    /// A read of the relationship that failed while one is shown: the failure is said with a way to
    /// read again. When it was the read after a stored write, the notices shown would predate that
    /// write, so they are held back as well (``CoachRelationshipModel/dueNotices``).
    private func readFailed(_ error: AccountError) -> some View {
        Section {
            FailureLine(text: SettingsWording.failure(error, otherwise: L10n.Errors.unknown))
            Button(String(localized: L10n.Common.retry)) {
                Task { await model.load() }
            }
        }
        .settingsRow()
    }

    /// The notices the person is told once, in the web's order, until they answer each. A failed
    /// answer is said under its notice, which stays until the server stores one; a stored answer
    /// closes its notice and is confirmed under the ones left, where it stood.
    @ViewBuilder private func notices(_ relationship: CoachRelationship, coach: String) -> some View {
        ForEach(model.dueNotices, id: \.self) { notice in
            CoachNoticeSection(notice: notice, coach: coach, isAnswering: !isWritable) { accepting in
                write(from: .notice(notice)) { await answer(notice, accepting: accepting) }
            }
            if writtenFrom == .notice(notice), model.answering.error != nil {
                Section { feedback }
                    .settingsRow()
            }
        }
        if case .notice = writtenFrom, model.confirmation != nil {
            Section { feedback }
                .settingsRow()
        }
    }

    private func answer(_ notice: CoachNotice, accepting: Bool) async {
        switch notice {
        case .assistant: _ = await model.answerAssistantNotice(keepSharing: accepting)
        case .missedSessions: _ = await model.answerMissedSessionNotice(keepOn: accepting)
        case .routineDetection: _ = await model.answerRoutineDetectionNotice(turnOn: accepting)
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
            .fixedSize(horizontal: false, vertical: true)
            let sharing = SwitchLabel(label: L10n.HumanCoach.shareTraining, hint: L10n.HumanCoach.shareTrainingHint)
            let isSharing = writing(relationship.sharing.consent, from: .sharing) { await model.setCoachSharing($0) }
            StackedControl {
                Toggle(isOn: isSharing) { sharing }
            } words: {
                sharing
            }
            .environment(\.isEnabled, isWritable)
            if writtenFrom == .sharing, hasFeedback {
                feedback
            }
        }
        .settingsRow()
    }

    @ViewBuilder private func consents(_ relationship: CoachRelationship, coach: String) -> some View {
        let rows = relationship.consentRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    consentRow(row, coach: coach)
                    if writtenFrom == .consent(row.kind), hasFeedback {
                        feedback
                    }
                }
            } header: {
                SectionHeader(String(localized: L10n.Delegation.coachConsentsTitle))
            } footer: {
                SettingsFooter(L10n.Delegation.coachConsentsHint(coach: coach))
            }
            .settingsRow()
        }
    }

    /// A consent the web's Sharing writes is a switch that writes, disabled while any write is in
    /// flight; the others are the system's switch held still, shown here and granted in the group.
    @ViewBuilder private func consentRow(_ row: CoachConsentRow, coach: String) -> some View {
        if row.answer(granting: !row.granted) != nil {
            let isOn = writing(row.granted, from: .consent(row.kind)) { granted in
                guard let answer = row.answer(granting: granted) else {
                    return false
                }
                return await model.setCoachConsent(answer)
            }
            let words = SwitchLabel(
                label: SettingsWording.consent(row.kind, coach: coach),
                hint: SettingsWording.consentHint(row.kind, coach: coach))
            StackedControl {
                Toggle(isOn: isOn) { words }
            } words: {
                words
            }
            .environment(\.isEnabled, isWritable)
        } else {
            let words = SwitchLabel(label: SettingsWording.consent(row.kind, coach: coach), hint: nil)
            StackedControl {
                Toggle(isOn: .constant(row.granted)) { words }
            } words: {
                words
            }
            .environment(\.isEnabled, false)
        }
    }

    /// Whether the notices' answers and the switches that write take a tap: not while a write is
    /// in flight, counted from the tap (``isSending``) so a second tap never lands before the
    /// model starts the first.
    private var isWritable: Bool {
        !model.answering.isSaving && !isSending
    }

    /// A switch's binding: it reads what the server stored and writes a change through `send`.
    /// While that write is in flight it shows the value asked for; once it ends it shows what the
    /// server stored, so a write the server refuses puts the switch back where it was.
    private func writing(
        _ stored: Bool, from place: CoachWritePlace, send: @escaping (Bool) async -> Bool
    ) -> Binding<Bool> {
        Binding(
            get: { requested?.place == place ? requested?.value ?? stored : stored },
            set: { value in
                requested = RequestedSwitch(place: place, value: value)
                write(from: place) { _ = await send(value) }
            })
    }

    private func write(from place: CoachWritePlace, _ send: @escaping () async -> Void) {
        writtenFrom = place
        isSending = true
        Task {
            await send()
            requested = nil
            isSending = false
        }
    }

    private var hasFeedback: Bool {
        model.answering.error != nil || model.confirmation != nil
    }

    /// The last write's failure, or the line confirming it, as the web's toasts word them.
    @ViewBuilder private var feedback: some View {
        if let error = model.answering.error {
            FailureLine(text: SettingsWording.failure(error, otherwise: L10n.Groups.consentFailed))
        } else if let confirmation = model.confirmation {
            WriteConfirmationLine(words: SettingsWording.confirmation(confirmation))
        }
    }
}

/// Where on the coach's screen a write was given: its line is said right under it, where the
/// person is looking, whatever the length of the screen.
private enum CoachWritePlace: Equatable {
    case notice(CoachNotice)
    case sharing
    case consent(CoachConsentKind)
}

/// A switch set by the person whose write has not ended, and the value they set it to.
private struct RequestedSwitch: Equatable {
    let place: CoachWritePlace
    let value: Bool
}

/// A switch's label, and the web's description under it when the switch writes, each whole at
/// every text size and read as one element, the switch's name.
private struct SwitchLabel: View {
    let label: LocalizedStringResource
    let hint: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(label)
                .borealText(.subheadline)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            if let hint {
                SettingsFooter(hint)
            }
        }
        .accessibilityElement(children: .combine)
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
                        .fixedSize(horizontal: false, vertical: true)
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
                SettingsFooter(L10n.HumanCoach.ReadLog.hint(months: String(months)))
            }
        }
        .settingsRow()
    }
}

/// One read: when, by whom, which data, and whether it left Dravr. The coach and the time share a
/// line, or the time goes under the coach at the accessibility text sizes, where one line cannot
/// hold both.
private struct ReadRow: View {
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
            if let dataClass {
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

    private var dataClass: LocalizedStringResource? {
        switch CoachReadClass(read) {
        case .training: L10n.HumanCoach.ReadLog.training
        case .wellness: L10n.HumanCoach.ReadLog.wellness
        case .other: nil
        }
    }
}
