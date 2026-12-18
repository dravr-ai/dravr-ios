// ABOUTME: The sheet an answer that shares more with the coach goes through: the choice's whole text, then Allow or Cancel.
// ABOUTME: Consent under Law 25 and the GDPR is given with the full information in view, so nothing is granted before it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The words of one consent sheet.
struct CoachConsentWords {
    /// The choice's name, the sheet's title.
    let title: LocalizedStringResource
    /// Everything the web says about the choice.
    let text: CoachChoiceText
    /// The answer that grants: Allow for a switch, the notice's own answer for a notice.
    let confirm: LocalizedStringResource
}

/// Asks before an answer that turns a sharing on or keeps one: the whole text, then the answer
/// that grants and Cancel, of the same weight as a notice's two answers, so the sheet leans
/// neither way. Swiping the sheet away cancels too. Turning something off never comes here.
struct CoachConsentSheet: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let words: CoachConsentWords
    let allow: () -> Void
    let cancel: () -> Void

    /// The answer that grants, by an identifier: a notice's answer has the label of the notice's
    /// own button, still in the view tree under the sheet, so a test names the sheet's one.
    static let allowIdentifier = "coach-consent-allow"

    var body: some View {
        SheetScaffold(
            title: String(localized: words.title), principal: { EmptyView() },
            content: {
                CoachChoiceTextView(text: words.text, style: .body)
            },
            footer: {
                // Side by side, or one above the other at the accessibility text sizes, where each
                // label needs the sheet's whole width.
                let layout =
                    dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: BorealTokens.Spacing.small))
                    : AnyLayout(HStackLayout(spacing: BorealTokens.Spacing.small))
                layout {
                    answer(words.confirm, action: allow)
                        .accessibilityIdentifier(Self.allowIdentifier)
                    answer(L10n.Common.cancel, action: cancel)
                }
            }
        )
        // Half the screen holds a few lines at the accessibility text sizes: there the sheet opens
        // whole, its text read by scrolling down to its answers.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
    }

    private func answer(_ label: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(BorealPillButtonStyle(.neutral))
    }
}

#if DEBUG
    #Preview("Coach consent sheet") {
        Color.clear
            .sheet(isPresented: .constant(true)) {
                CoachConsentSheet(
                    words: CoachConsentWords(
                        title: SettingsWording.shortLabel(.assistant),
                        text: SettingsWording.consentText(.assistant, coach: "Marc"),
                        confirm: L10n.HumanCoach.SharingScreen.allow),
                    allow: {}, cancel: {})
            }
    }
#endif
