// ABOUTME: One planned session, opened from the week: its steps, and from today on the day it is on, its words, rest and removal.
// ABOUTME: Each change lands on the plan as it is saved; the sheet closes on it, and the week says what it did.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The session's sheet. A day that has passed is only read.
struct SessionSheet: View {
    let session: PlanDay
    /// The week the session was opened from, for the athlete's today and how far their plan goes.
    let snapshot: PlanSnapshot
    let edits: OwnPlanModel
    @State private var draft: SessionDraft
    @State private var isAskingToRemove = false
    @State private var isAskingToDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(session: PlanDay, snapshot: PlanSnapshot, edits: OwnPlanModel) {
        self.session = session
        self.snapshot = snapshot
        self.edits = edits
        _draft = State(initialValue: SessionDraft(session))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    summary.settingsRow()
                }
                if let refusal {
                    Section { FailureLine(text: refusal).settingsRow() }
                }
                if let date = session.date.civil, date >= snapshot.today {
                    SessionMoveSection(
                        date: date, choices: snapshot.today...max(date, snapshot.paging.latest.adding(days: 6)),
                        isBlocked: draft.isChanged, isWorking: edits.isWorking
                    ) { target in
                        run { await edits.move(session, to: target) }
                    }
                    SessionWordsSection(draft: $draft, isWorking: edits.isWorking) { written in
                        run { await edits.write(written, over: session) }
                    }
                    choices(date)
                }
            }
            .settingsForm()
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        if draft.isChanged {
                            isAskingToDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                }
            }
            .confirmationDialog(
                Text(L10n.Plan.Editor.discardTitle), isPresented: $isAskingToDiscard, titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    dismiss()
                } label: {
                    Text(L10n.Plan.Editor.discardConfirm)
                }
                Button(role: .cancel) {
                } label: {
                    Text(L10n.Plan.Editor.keepEditing)
                }
            } message: {
                Text(L10n.Plan.Editor.discardBody(date: title))
            }
        }
        .tint(BorealTokens.Colors.primary)
        .interactiveDismissDisabled(draft.isChanged || edits.isWorking)
    }

    private var title: String {
        session.date.civil.map { OwnPlanWords.day($0, locale: locale) } ?? session.date.text
    }

    private var summary: some View {
        SessionSection(
            title: session.workout, detail: PlanWords.detail(session, locale: locale), showsLeadingRule: false,
            lead: { EmptyView() },
            rows: {
                ForEach(Array(SessionStructure.blocks(session.steps).enumerated()), id: \.offset) { _, block in
                    SessionBlockRow(block: block)
                }
            })
    }

    /// Rest, and removal for a date that holds another session: the server keeps a date's last entry.
    private func choices(_ date: CivilDate) -> some View {
        Section {
            Button {
                run { await edits.rest(session) }
            } label: {
                Label(String(localized: L10n.Plan.Editor.restDay), systemImage: "sofa")
            }
            .settingsRow()
            if DayPlan(snapshot.calendar.day(on: date)).sessions.count > 1 {
                Button(role: .destructive) {
                    isAskingToRemove = true
                } label: {
                    Label(String(localized: L10n.Plan.Editor.removeSession), systemImage: "trash")
                        .foregroundStyle(BorealTokens.Colors.error)
                }
                .settingsRow()
                .confirmationDialog(
                    Text(L10n.Plan.Editor.removeTitle), isPresented: $isAskingToRemove, titleVisibility: .visible
                ) {
                    Button(role: .destructive) {
                        run { await edits.remove(session) }
                    } label: {
                        Text(L10n.Plan.Editor.removeConfirm)
                    }
                } message: {
                    Text(L10n.Plan.SelfStrings.Editor.removeBody(workout: session.workout, date: title))
                }
            }
        }
        .borealText(.body)
        .environment(\.isEnabled, !edits.isWorking && !draft.isChanged)
    }

    /// Sends one edit and closes the sheet once the plan holds it, or once the plan turned out to have
    /// changed, which the week then shows. Any other refusal is said here.
    private func run(_ edit: @escaping () async -> Void) {
        Task {
            await edit()
            if edits.refusal == nil || edits.refusal == .planChanged {
                dismiss()
            }
        }
    }

    private var refusal: LocalizedStringResource? {
        switch edits.refusal {
        case nil, .planChanged: nil
        case .dateFull(let date):
            L10n.Plan.Editor.dateFull(
                date: OwnPlanWords.day(date, locale: locale), max: OwnPlanModel.sessionsPerDate.formatted())
        case .pastDate: L10n.Plan.SelfStrings.pastDate
        case .lastSession: L10n.Plan.SelfStrings.lastSession(date: title)
        case .failed: L10n.Plan.Editor.saveFailed
        }
    }
}

/// The day the session is on, and the way to another.
private struct SessionMoveSection: View {
    let date: CivilDate
    let choices: ClosedRange<CivilDate>
    /// Whether words typed over the session are not saved, which a move would lose.
    let isBlocked: Bool
    let isWorking: Bool
    let move: (CivilDate) -> Void
    @State private var target: Date
    @Environment(\.locale) private var locale

    init(
        date: CivilDate, choices: ClosedRange<CivilDate>, isBlocked: Bool, isWorking: Bool,
        move: @escaping (CivilDate) -> Void
    ) {
        self.date = date
        self.choices = choices
        self.isBlocked = isBlocked
        self.isWorking = isWorking
        self.move = move
        _target = State(initialValue: date.start(in: .gmt))
    }

    var body: some View {
        let chosen = CivilDate(target, in: .gmt)
        Section {
            // Civil dates are drawn in UTC, as every date of the plan is, so the phone's zone moves none.
            DatePicker(
                selection: $target, in: choices.lowerBound.start(in: .gmt)...choices.upperBound.start(in: .gmt),
                displayedComponents: .date
            ) {
                Text(L10n.Plan.SelfStrings.Editor.date)
            }
            .environment(\.timeZone, .gmt)
            .settingsRow()
            if chosen != date {
                Button {
                    move(chosen)
                } label: {
                    Text(L10n.Plan.SelfStrings.Editor.moveTo(date: OwnPlanWords.day(chosen, locale: locale)))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
                .environment(\.isEnabled, !isBlocked && !isWorking)
                .settingsRow()
            }
        } footer: {
            SettingsFooter(
                isBlocked ? L10n.Plan.SelfStrings.Editor.saveBeforeMove : L10n.Plan.SelfStrings.Editor.moveHint)
        }
        .borealText(.body)
    }
}

/// The session's words: its title, its length unless its steps make it, and its intensity.
private struct SessionWordsSection: View {
    @Binding var draft: SessionDraft
    let isWorking: Bool
    let save: (HandWrittenDay) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Section {
            field(L10n.Plan.Editor.workout, $draft.title)
            if draft.statesLength {
                field(L10n.Plan.Editor.duration, $draft.minutes).keyboardType(.numberPad)
            }
            field(L10n.Plan.Editor.intensity, $draft.intensity)
            if draft.isChanged {
                Button {
                    if let written = draft.written {
                        save(written)
                    }
                } label: {
                    Text(L10n.Common.save).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
                .environment(\.isEnabled, draft.written != nil && !isWorking)
                .settingsRow()
            }
        } header: {
            SectionHeader(String(localized: L10n.Plan.Editor.editSession))
        }
        .borealText(.body)
    }

    private func field(_ label: LocalizedStringResource, _ text: Binding<String>) -> some View {
        LabeledContent {
            TextField(text: text, axis: .vertical) { Text(label) }
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .accessibilityLabel(Text(label))
        } label: {
            Text(label)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .accessibilityHidden(true)
        }
        .settingsRow()
    }
}
