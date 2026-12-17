// ABOUTME: The health check (PAR-Q+) sheet: seven questions shown word for word, « none apply » in one tap, or a no and a yes each.
// ABOUTME: A yes blocks nothing: it tells the person's agent where to take care. Closing the sheet puts the check off.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The sheet: it reads the questions, and closes once the server holds the answers.
struct HealthCheckSheet: View {
    @State private var check: HealthCheckModel
    /// Closes the sheet; `true` when the answers were stored.
    private let close: (_ stored: Bool) -> Void

    init(app: AppModel, close: @escaping (_ stored: Bool) -> Void) {
        _check = State(initialValue: app.makeHealthCheckModel())
        self.close = close
    }

    var body: some View {
        SheetScaffold(
            title: String(localized: L10n.Onboarding.parqHeading), onClose: { close(false) },
            principal: { EmptyView() },
            content: { content },
            footer: {
                if check.questions.value != nil {
                    HealthCheckActions(check: check, close: close)
                }
            }
        )
        .presentationDetents([.large])
        .task { await check.load() }
    }

    @ViewBuilder private var content: some View {
        if let questions = check.questions.value {
            HealthCheckQuestions(check: check, questions: questions)
        } else if check.questions.error != nil {
            ContentState(
                .failure, symbol: "exclamationmark.bubble", title: String(localized: L10n.Onboarding.Parq.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await check.load() }
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
        } else {
            LoadingState(String(localized: L10n.Common.loading))
        }
    }
}

/// The questions, read as a list or answered one by one.
private struct HealthCheckQuestions: View {
    let check: HealthCheckModel
    let questions: [HealthQuestion]

    var body: some View {
        Text(check.isAnsweringEach ? L10n.Onboarding.Parq.answerEach : L10n.Onboarding.Parq.intro)
            .borealText(.subheadline)
            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            .fixedSize(horizontal: false, vertical: true)
        ForEach(questions) { question in
            if check.isAnsweringEach {
                CheckInChoiceGroup(
                    title: question.text,
                    options: [
                        .init(value: false, title: String(localized: L10n.Companion.Settings.answerNo)),
                        .init(value: true, title: String(localized: L10n.Companion.Settings.answerYes)),
                    ],
                    selection: Binding(
                        get: { check.answers[question.id] }, set: { check.answer(question.id, yes: $0) }))
            } else {
                Text(verbatim: question.text)
                    .borealText(.body)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if check.hasYes {
            StatusLine(String(localized: L10n.Onboarding.Parq.yesNote), tone: .neutral)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let error = check.saving.error {
            FailureLine(text: SettingsWording.failure(error, otherwise: L10n.Onboarding.Parq.saveFailed))
        }
    }
}

/// The sheet's answers: none applies or some do, then the send once every question has one.
private struct HealthCheckActions: View {
    let check: HealthCheckModel
    let close: (_ stored: Bool) -> Void

    var body: some View {
        VStack(spacing: BorealTokens.Spacing.small) {
            if check.isAnsweringEach {
                action(check.isComplete ? L10n.Onboarding.continueButton : L10n.Onboarding.parqAnswerAll) {
                    Task { await finish(check.submit) }
                }
                .environment(\.isEnabled, check.isComplete && !check.saving.isSaving)
                action(L10n.Onboarding.Parq.backToNone) { check.backToNone() }
                    .buttonStyle(BorealPillButtonStyle(.neutral))
                    .environment(\.isEnabled, !check.saving.isSaving)
            } else {
                action(L10n.Onboarding.Parq.noneApply) { Task { await finish(check.submitNone) } }
                    .environment(\.isEnabled, !check.saving.isSaving)
                action(L10n.Onboarding.Parq.someApply) { check.answerEach() }
                    .buttonStyle(BorealPillButtonStyle(.neutral))
                    .environment(\.isEnabled, !check.saving.isSaving)
            }
        }
    }

    private func action(_ words: LocalizedStringResource, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(words).frame(maxWidth: .infinity, minHeight: ComponentMetrics.minimumHitTarget)
        }
    }

    private func finish(_ send: () async -> Bool) async {
        if await send() {
            close(true)
        }
    }
}
