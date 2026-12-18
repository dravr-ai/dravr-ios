// ABOUTME: The rows of one choice on the athlete's coach screen: its switch or its held state, and its whole text on demand.
// ABOUTME: Plain views: each row states the choice in a name and one line; "What this shares" opens every sentence of it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// A switch the coach's screen writes: its name, and under it one line saying what it does.
/// VoiceOver reads the name, the switch's value, then that line as its hint, never the whole text.
struct CoachSwitchRow: View {
    let label: LocalizedStringResource
    let line: LocalizedStringResource
    let isOn: Binding<Bool>

    var body: some View {
        let words = SwitchLabel(label: label, hint: line)
        StackedControl {
            Toggle(isOn: isOn) { words }
                .accessibilityLabel(Text(label))
                .accessibilityHint(Text(line))
        } words: {
            words
        }
        .carriesDetails()
    }
}

/// A consent the web grants, shown as it stands: its name, where it is changed, and On or Off.
/// It is not a switch: a held switch reads as one that is broken.
struct CoachHeldRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let label: LocalizedStringResource
    let line: LocalizedStringResource
    let isOn: Bool

    var body: some View {
        let value = isOn ? L10n.HumanCoach.SharingScreen.Row.valueOn : L10n.HumanCoach.SharingScreen.Row.valueOff
        // The state beside the name, or under it at the accessibility text sizes, where the name
        // needs the row's whole width.
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.small))
        layout {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(label)
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                SettingsFooter(line)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value)
                .borealText(.subheadline)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(value))
        .accessibilityHint(Text(line))
        .carriesDetails()
    }
}

/// "What this shares": the whole text of the choice above it, folded until asked for. It sits under
/// that choice's row with no rule between them, so the two read as one.
struct CoachDetailsRow: View {
    let text: CoachChoiceText

    var body: some View {
        DisclosureGroup {
            CoachChoiceTextView(text: text)
                .padding(.bottom, BorealTokens.Spacing.extraSmall)
        } label: {
            Text(L10n.HumanCoach.SharingScreen.details)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .listRowSeparator(.hidden, edges: .top)
        .listRowInsets(.top, 0)
    }
}

extension View {
    /// The row a ``CoachDetailsRow`` hangs under: no rule and no inset at its foot, so the two read
    /// as one item, the details row keeping its own 44 pt height for its tap.
    func carriesDetails() -> some View {
        listRowSeparator(.hidden, edges: .bottom)
            .listRowInsets(.bottom, 0)
    }
}

/// A choice's whole text: the sentence naming what it allows, set apart, then the paragraphs.
struct CoachChoiceTextView: View {
    let text: CoachChoiceText
    var style: BorealTextStyle = .footnote

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            if let statement = text.statement {
                Text(statement)
                    .borealText(style)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(text.paragraphs.indices, id: \.self) { index in
                Text(text.paragraphs[index])
                    .borealText(style)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
    #Preview("Coach choice rows") {
        Form {
            Section {
                CoachSwitchRow(
                    label: L10n.HumanCoach.shareTraining, line: L10n.HumanCoach.SharingScreen.Row.sharingLine,
                    isOn: .constant(true))
                CoachDetailsRow(text: SettingsWording.sharingText)
            }
            Section {
                CoachSwitchRow(
                    label: SettingsWording.shortLabel(.routineDetection), line: SettingsWording.line(.routineDetection),
                    isOn: .constant(false))
                CoachDetailsRow(text: SettingsWording.consentText(.routineDetection, coach: "Marc"))
                CoachHeldRow(
                    label: SettingsWording.shortLabel(.healthRecords), line: SettingsWording.line(.healthRecords),
                    isOn: false)
                CoachDetailsRow(text: SettingsWording.consentText(.healthRecords, coach: "Marc"))
            }
        }
        .settingsForm()
    }
#endif
