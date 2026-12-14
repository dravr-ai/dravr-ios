// ABOUTME: A run of a coach's private lane in the room: tinted apart, under « Visible par toi seulement · Léa ne le voit pas ».
// ABOUTME: Also the note alone, which heads a coach's own thread about an athlete, and the lane's own read failure.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrDesign
import DravrStrings
import SwiftUI

/// The note that says who reads what follows: the coach alone, never the athlete it names. Its ink
/// is the info container's, which holds small text on the lane's info wash in both appearances.
struct PrivateLaneNote: View {
    let athleteName: String

    var body: some View {
        Label {
            Text(L10n.Companion.Coach.Room.privateNote(name: athleteName))
        } icon: {
            Image(systemName: "lock.fill")
                .accessibilityHidden(true)
        }
        .borealText(.caption)
        .fontWeight(BorealTokens.Weight.semibold)
        .foregroundStyle(BorealTokens.Colors.onInfoContainer)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A run of private lines drawn as one block, its note first.
///
/// The block is content, so its tint is flat colour from the tokens, never glass: the info
/// colour at the share the canvas's private wash uses.
struct PrivateLaneBlock<Content: View>: View {
    let athleteName: String
    @ViewBuilder let content: Content

    /// The share of the info colour the block is washed with, the canvas's `--wash-private`.
    private static var washShare: Double { 0.09 }

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            PrivateLaneNote(athleteName: athleteName)
            content
        }
        .padding(.horizontal, BorealTokens.Spacing.small)
        .padding(.vertical, BorealTokens.Spacing.smMd)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            BorealTokens.Colors.info.opacity(Self.washShare),
            in: RoundedRectangle(cornerRadius: BorealTokens.Radius.extraExtraLarge, style: .continuous))
    }
}

/// The lane's read failed while the room read fine: said inside the lane, with a retry, so the
/// room the coach opened stays as it is.
struct PrivateLaneFailure: View {
    let athleteName: String
    let error: APIError
    let retry: () -> Void

    var body: some View {
        PrivateLaneBlock(athleteName: athleteName) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BorealTokens.Spacing.small) { content }
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) { content }
            }
        }
    }

    @ViewBuilder private var content: some View {
        StatusLine(String(localized: error.failureMessage), tone: .error)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        Button(String(localized: L10n.Common.retry), action: retry)
            .buttonStyle(BorealPillButtonStyle(.tonal))
    }
}

#Preview("Private lane failed") {
    PrivateLaneFailure(athleteName: "Léa", error: .transport(.offline)) {}
        .padding()
        .background(BorealTokens.Colors.surface)
}

#Preview("Private lane") {
    PrivateLaneBlock(athleteName: "Léa") {
        Text(verbatim: "Third Thursday in a row under 6 h of sleep (Garmin).")
            .borealText(.body)
    }
    .padding()
    .background(BorealTokens.Colors.surface)
}
