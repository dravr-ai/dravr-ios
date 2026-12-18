// ABOUTME: The athlete's side of one group's human coach: what the coach gets now, the choices that change it, the reads.
// ABOUTME: Notices take an answer and the web's Sharing switches write; an answer that shares more asks first, in full.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// One group's human coach, titled with the coach's name: the row it opens from names the coach,
/// and every sentence on it is about what that coach gets. The group it holds for heads the summary.
///
/// It leads with a summary of what the coach and their AI tools get now, then the one-time notices,
/// then the choices, each a name and one line with its whole text under "What this shares". It writes
/// what the web's Group info → Sharing writes: the notices' answers, coach sharing, and the assistant
/// read, missed-session check and routine detection switches. The notices' copy says the answer
/// can be changed "below", which holds only while those switches write. Wellness and health
/// records stay shown and held: the web grants them in their own block, which asks before a revoke.
///
/// An answer that turns a sharing on or keeps one is consent under Québec's Law 25 and the GDPR,
/// and consent is given with the full information in view: it goes through ``CoachConsentSheet``,
/// which shows the choice's whole text before its Allow, and nothing is written until then. An
/// answer that turns something off is written at once.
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
    /// The answer that shares more, waiting on the consent sheet. Its switch stays off meanwhile.
    @State private var asking: CoachWritePlace?

    var body: some View {
        Form {
            if let relationship = model.relationship.value, let coach = relationship.coachName(viewerID: viewerID) {
                if let error = model.relationship.error {
                    readFailed(error)
                }
                CoachSharingSummarySection(summary: relationship.summary, coach: coach, group: relationship.group.name)
                notices(coach: coach)
                sharing(relationship)
                consents(relationship, coach: coach)
                CoachReadLogSection(reads: model.reads) { await model.loadReads() }
            } else if let error = model.relationship.error {
                LoadFailedRow(text: SettingsWording.failure(error, otherwise: L10n.Errors.unknown)) {
                    await model.load()
                }
            } else {
                LoadingRow()
            }
        }
        .settingsForm()
        .navigationTitle(Text(verbatim: model.relationship.value?.coachName(viewerID: viewerID) ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $asking) { place in
            if let coach = model.relationship.value?.coachName(viewerID: viewerID) {
                CoachConsentSheet(
                    words: SettingsWording.consentWords(place, coach: coach), allow: { grant(place) },
                    cancel: { asking = nil })
            }
        }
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
                announce([SettingsWording.coachFailure(failure)])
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
    @ViewBuilder private func notices(coach: String) -> some View {
        ForEach(model.dueNotices, id: \.self) { notice in
            CoachNoticeSection(
                notice: notice, coach: coach, isAnswering: !isWritable, accept: { asking = .notice(notice) },
                decline: { write(from: .notice(notice)) { await send(false, from: .notice(notice)) } })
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

    private func sharing(_ relationship: CoachRelationship) -> some View {
        Section {
            CoachSwitchRow(
                label: L10n.HumanCoach.shareTraining, line: L10n.HumanCoach.SharingScreen.Row.sharingLine,
                isOn: writing(relationship.sharing.consent, from: .sharing)
            )
            .environment(\.isEnabled, isWritable)
            CoachDetailsRow(text: SettingsWording.sharingText)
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
                    consentRow(row)
                    CoachDetailsRow(text: SettingsWording.consentText(row.kind, coach: coach))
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
    /// flight; the others are shown as they stand, granted in the web's own block.
    @ViewBuilder private func consentRow(_ row: CoachConsentRow) -> some View {
        let label = SettingsWording.shortLabel(row.kind)
        let line = SettingsWording.line(row.kind)
        if row.answer(granting: !row.granted) != nil {
            CoachSwitchRow(label: label, line: line, isOn: writing(row.granted, from: .consent(row.kind)))
                .environment(\.isEnabled, isWritable)
        } else {
            CoachHeldRow(label: label, line: line, isOn: row.granted)
        }
    }

    /// Whether the notices' answers and the switches that write take a tap: not while a write is
    /// in flight, counted from the tap (``isSending``) so a second tap never lands before the
    /// model starts the first.
    private var isWritable: Bool {
        !model.answering.isSaving && !isSending
    }

    /// A switch's binding: it reads what the server stored. Turning it off writes at once;
    /// turning it on asks first, through the consent sheet. While a write is in flight the switch
    /// shows the value asked for; once it ends it shows what the server stored, so a write the
    /// server refuses puts the switch back where it was.
    private func writing(_ stored: Bool, from place: CoachWritePlace) -> Binding<Bool> {
        Binding(
            get: { requested?.place == place ? requested?.value ?? stored : stored },
            set: { value in
                guard !value else {
                    asking = place
                    return
                }
                requested = RequestedSwitch(place: place, value: false)
                write(from: place) { await send(false, from: place) }
            })
    }

    /// The person allowed `place` on the consent sheet: the sheet closes, and the grant is written.
    private func grant(_ place: CoachWritePlace) {
        asking = nil
        requested = RequestedSwitch(place: place, value: true)
        write(from: place) { await send(true, from: place) }
    }

    /// Writes the answer `place` gives: `granting` turns on or keeps, else turns off or declines.
    private func send(_ granting: Bool, from place: CoachWritePlace) async {
        switch place {
        case .sharing:
            _ = await model.setCoachSharing(granting)
        case .consent(let kind):
            let row = model.relationship.value?.consentRows.first { $0.kind == kind }
            if let answer = row?.answer(granting: granting) {
                _ = await model.setCoachConsent(answer)
            }
        case .notice(.assistant):
            _ = await model.answerAssistantNotice(keepSharing: granting)
        case .notice(.missedSessions):
            _ = await model.answerMissedSessionNotice(keepOn: granting)
        case .notice(.routineDetection):
            _ = await model.answerRoutineDetectionNotice(turnOn: granting)
        }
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
            FailureLine(text: SettingsWording.coachFailure(error))
        } else if let confirmation = model.confirmation {
            WriteConfirmationLine(words: SettingsWording.confirmation(confirmation))
        }
    }
}

/// Where on the coach's screen an answer was given: its line is said right under it, where the
/// person is looking, whatever the length of the screen; and, while it waits on the consent sheet,
/// which answer that sheet asks about.
enum CoachWritePlace: Hashable, Identifiable {
    case notice(CoachNotice)
    case sharing
    case consent(CoachConsentKind)

    /// The screen asks about one answer at a time.
    var id: Self { self }
}

/// A switch set by the person whose write has not ended, and the value they set it to.
private struct RequestedSwitch: Equatable {
    let place: CoachWritePlace
    let value: Bool
}
