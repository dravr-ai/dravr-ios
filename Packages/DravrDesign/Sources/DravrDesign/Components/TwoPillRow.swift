// ABOUTME: Two pill buttons that answer one question side by side, such as « Proposer à Léa » and « Plus tard ».
// ABOUTME: They share the row at the ordinary text sizes and stack at the accessibility sizes; a label wraps, never cut.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// Two answers to one question, as pill buttons: a draft's « Proposer » and « Plus tard », a
/// proposal's « Valider » and « Garder ».
///
/// The two pills share the row equally at the ordinary text sizes, and a label longer than its half
/// wraps to a second line at its full height. At the accessibility sizes each pill takes the whole
/// width, one under the other. The choice is made on the text size, not on whether the labels fit:
/// measured to fit, the longer pill was squeezed into its half and its label cut.
///
/// ```swift
/// TwoPillRow(
///     .init(publishTitle, kind: .filled, action: publish),
///     .init(laterTitle, kind: .neutral, action: setAside))
/// ```
public struct TwoPillRow: View {
    /// One of the two answers.
    public struct Pill {
        let title: String
        let kind: BorealPillButtonStyle.Kind
        let action: () -> Void

        /// Creates an answer: the label it shows, how much attention it asks for, and what a tap does.
        public init(_ title: String, kind: BorealPillButtonStyle.Kind, action: @escaping () -> Void) {
            self.title = title
            self.kind = kind
            self.action = action
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let first: Pill
    private let second: Pill

    /// Creates the row: `first` leads, `second` trails, or sits under it at the accessibility sizes.
    public init(_ first: Pill, _ second: Pill) {
        self.first = first
        self.second = second
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        let layout =
            Self.stacks(at: dynamicTypeSize)
            ? AnyLayout(VStackLayout(spacing: BorealTokens.Spacing.small))
            : AnyLayout(HStackLayout(spacing: BorealTokens.Spacing.small))
        // Laid out at its ideal height, the row lets the shorter pill grow to the taller one's height,
        // so two pills side by side stay one height when one label wraps.
        layout {
            button(first)
            button(second)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Whether the pills stand one under the other: at the accessibility sizes only.
    static func stacks(at size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize
    }

    private func button(_ pill: Pill) -> some View {
        Button(action: pill.action) {
            // The label is laid out at its full height before it takes the width, so a label longer
            // than its half wraps instead of being cut.
            Text(verbatim: pill.title)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(BorealPillButtonStyle(pill.kind))
    }
}

#if DEBUG
    #Preview("Two pills") {
        VStack(spacing: BorealTokens.Spacing.medium) {
            TwoPillRow(.init("Proposer à Léa", kind: .filled) {}, .init("Plus tard", kind: .neutral) {})
            TwoPillRow(.init("Valider 3 × 8", kind: .tonal) {}, .init("Garder 4 × 8", kind: .neutral) {})
            TwoPillRow(.init("Proposer à Léa", kind: .filled) {}, .init("Plus tard", kind: .neutral) {})
                .environment(\.dynamicTypeSize, .accessibility3)
        }
        .padding()
        .background(BorealTokens.Colors.surface)
    }
#endif
