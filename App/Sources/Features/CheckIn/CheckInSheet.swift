// ABOUTME: The check-in sheet behind « Je précise… »: last night as a fact, legs, energy and pain, a note and a pause.
// ABOUTME: Scrolls, becomes lists at the accessibility sizes, and sends through the check-in store, which queues it offline.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// Who an answer goes to: the human coach when there is one, and the agent.
struct CheckInRecipients: Equatable {
    /// The human coach's name; `nil` for an athlete with none.
    let coach: String?
    /// The agent's name.
    let agent: String

    /// Both names, as the send button and the note's label say them.
    var names: String {
        CheckInWording.recipients(coach: coach, agent: agent)
    }
}

/// The sheet: owns the form, hands the answer to the store and closes unless the server refused it.
struct CheckInSheet: View {
    let store: CheckInStore
    let recipients: CheckInRecipients
    /// The provider cards, which name the source of last night.
    let cards: [ProviderCard]
    let close: () -> Void
    @State private var form: CheckInForm

    init(store: CheckInStore, recipients: CheckInRecipients, cards: [ProviderCard], close: @escaping () -> Void) {
        self.store = store
        self.recipients = recipients
        self.cards = cards
        self.close = close
        // An answer still within its window opens the form on it.
        _form = State(initialValue: CheckInForm(editing: store.changeable))
    }

    var body: some View {
        SheetScaffold(
            title: String(localized: L10n.Companion.CheckIn.title), onClose: close,
            principal: { EmptyView() },
            content: {
                CheckInFormView(
                    form: form, night: store.today?.lastNight, cards: cards, recipients: recipients,
                    rejection: store.rejection != nil)
            },
            footer: {
                Button {
                    Task { await send() }
                } label: {
                    Text(L10n.Companion.CheckIn.sendTo(names: recipients.names))
                        .frame(maxWidth: .infinity, minHeight: ComponentMetrics.minimumHitTarget)
                }
                .environment(\.isEnabled, form.canSend && !store.isSending)
            }
        )
        .presentationDetents([.large])
    }

    private func send() async {
        guard let answer = form.answer else {
            return
        }
        let outcome = await store.submit(answer)
        if case .rejected = outcome {
            return
        }
        close()
    }
}

/// The form's body, with no store behind it.
struct CheckInFormView: View {
    @Bindable var form: CheckInForm
    let night: MeasuredNight?
    let cards: [ProviderCard]
    let recipients: CheckInRecipients
    let rejection: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
            if let night {
                nightRow(night)
            }
            CheckInChoiceGroup(
                title: String(localized: L10n.Companion.CheckIn.Legs.title),
                options: CheckInLegs.allCases.map {
                    .init(value: $0, title: String(localized: CheckInWording.legs($0)))
                },
                selection: Binding(get: { form.legs }, set: { form.legs = $0 ?? form.legs }))
            CheckInChoiceGroup(
                title: String(localized: L10n.Companion.CheckIn.Energy.title),
                options: CheckInEnergy.allCases.map {
                    .init(value: $0, title: String(localized: CheckInWording.energy($0)))
                },
                selection: Binding(get: { form.energy }, set: { form.energy = $0 ?? form.energy }))
            CheckInChoiceGroup(
                title: String(localized: L10n.Companion.CheckIn.Pain.title),
                options: CheckInPainLevel.allCases.map {
                    .init(value: $0, title: String(localized: CheckInWording.pain($0)))
                },
                selection: $form.pain)
            note
            pauses
            if rejection {
                StatusLine(String(localized: L10n.Companion.CheckIn.rejected), tone: .error)
            }
        }
    }

    /// Last night as a source measured it: stated, never asked.
    @ViewBuilder private func nightRow(_ night: MeasuredNight) -> some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.smMd))
        layout {
            Label {
                Text(L10n.Companion.CheckIn.night).borealText(.callout)
            } icon: {
                Image(systemName: "moon.zzz")
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: BorealTokens.Spacing.small)
            }
            Text(verbatim: CheckInWording.night(night, cards: cards))
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
        .frame(minHeight: ComponentMetrics.minimumHitTarget)
        .accessibilityElement(children: .combine)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(L10n.Companion.CheckIn.noteFor(name: recipients.coach ?? recipients.agent))
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            TextField(text: $form.note, prompt: .fieldPrompt(L10n.Companion.CheckIn.notePlaceholder), axis: .vertical) {
                Text(L10n.Companion.CheckIn.noteFor(name: recipients.coach ?? recipients.agent))
            }
            .borealText(.body)
            .frame(minHeight: ComponentMetrics.minimumHitTarget)
            .accessibilityLabel(Text(L10n.Companion.CheckIn.noteFor(name: recipients.coach ?? recipients.agent)))
        }
    }

    private var pauses: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.smPlus) {
            Text(L10n.Companion.CheckIn.Pause.title)
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .accessibilityAddTraits(.isHeader)
            let layout =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.small))
                : AnyLayout(HStackLayout(spacing: BorealTokens.Spacing.small))
            layout {
                ForEach(CheckInPause.allCases, id: \.self) { choice in
                    let isOn = form.pause == choice
                    Button {
                        form.togglePause(choice)
                    } label: {
                        Text(CheckInWording.pause(choice)).frame(minHeight: ComponentMetrics.minimumHitTarget)
                    }
                    .buttonStyle(BorealPillButtonStyle(isOn ? .filled : .neutral))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            if let coach = recipients.coach {
                Text(L10n.Companion.CheckIn.alertHint(name: coach))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
        }
    }
}

#Preview("Check-in form") {
    let form = CheckInForm()
    ScrollView {
        CheckInFormView(
            form: form,
            night: MeasuredNight(minutes: 340, endedAt: .now, source: "garmin", attribution: "Garmin Forerunner 965"),
            cards: [],
            recipients: CheckInRecipients(coach: "Marc", agent: "Dravr"), rejection: false
        )
        .padding()
    }
    .background(BorealTokens.Colors.surface)
}
