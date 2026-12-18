// ABOUTME: A one-time notice about the person's human coach, on the coach's screen, and the line confirming a write.
// ABOUTME: Plain views: which notices are due and what an answer writes are DravrAccount's; the screen wires the taps.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// One due notice: its title, a short statement naming the coach, its whole text as the web shows
/// it a tap away, and two answers of the same weight. The answer that keeps or turns on goes
/// through the consent sheet, which shows that whole text first; the other is written at once.
/// Both are disabled while any write of the screen is in flight.
struct CoachNoticeSection: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let notice: CoachNotice
    let coach: String
    let isAnswering: Bool
    /// Keep sharing, keep on or turn on: the screen asks first.
    let accept: () -> Void
    /// Stop sharing, turn off or not now.
    let decline: () -> Void

    var body: some View {
        let words = SettingsWording.notice(notice, coach: coach)
        Section {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                Text(words.title)
                    .borealText(.headline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(SettingsWording.statement(notice, coach: coach))
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, BorealTokens.Spacing.extraSmall)
            .carriesDetails()
            CoachDetailsRow(text: SettingsWording.noticeText(notice, coach: coach))
            // Side by side, or one above the other at the accessibility text sizes, where each
            // label needs the row's whole width.
            let layout =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: BorealTokens.Spacing.small))
                : AnyLayout(HStackLayout(spacing: BorealTokens.Spacing.small))
            layout {
                choice(words.accept, kind: .neutral, action: accept)
                // Stopping sharing ends the coach's access, so it carries the error ink the web's
                // `text-error` gives it; turning a check off or "Not now" stays neutral there too.
                choice(words.decline, kind: notice == .assistant ? .destructive : .neutral, action: decline)
            }
        }
        .settingsRow()
    }

    private func choice(
        _ label: LocalizedStringResource, kind: BorealPillButtonStyle.Kind, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(label)
                .frame(maxWidth: .infinity)
        }
        // An explicit style keeps each button its own target: a list row whose buttons keep the
        // automatic style runs every one of them on a tap anywhere in the row.
        .buttonStyle(BorealPillButtonStyle(kind))
        .environment(\.isEnabled, !isAnswering)
    }
}

/// The line confirming a stored write, as the web's toast words it: what is now true, and for
/// coach sharing what it means for the coach. Both keep their whole height at every text size: a
/// form does not measure a row again when the size changes.
struct WriteConfirmationLine: View {
    let words: WriteConfirmationWords

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            StatusLine(String(localized: words.title), tone: .success)
                .fixedSize(horizontal: false, vertical: true)
            if let detail = words.detail {
                Text(detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
    #Preview("Coach notices") {
        Form {
            ForEach(CoachNotice.allCases, id: \.self) { notice in
                CoachNoticeSection(
                    notice: notice, coach: "Marc", isAnswering: notice == .routineDetection, accept: {}, decline: {})
            }
            Section {
                WriteConfirmationLine(words: SettingsWording.confirmation(.sharingOff))
                WriteConfirmationLine(words: SettingsWording.confirmation(.consentsSaved))
            }
        }
        .settingsForm()
    }
#endif
