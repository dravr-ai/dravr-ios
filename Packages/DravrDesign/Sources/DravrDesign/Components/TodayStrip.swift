// ABOUTME: The strip above the composer that names the next session: when, what, and whether something about it is pending.
// ABOUTME: A system glass control that opens the Today sheet; its spoken sentence is written for it, not joined from parts.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The Today strip.
///
/// ```swift
/// TodayStrip(overline: whenAndWhere, title: day.workout, suffix: pendingLabel, accessibilityLabel: sentence) {
///     isTodayPresented = true
/// }
/// ```
public struct TodayStrip: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let overline: String
    private let title: String
    private let suffix: String?
    private let tone: StatusTone?
    private let bars: [StructureChart.Bar]
    private let accessibilityLabel: String
    private let accessibilityValue: String?
    private let action: (() -> Void)?

    /// Creates a strip.
    ///
    /// - Parameters:
    ///   - overline: When the session is and where it lives.
    ///   - title: The session.
    ///   - suffix: What is pending about it, set after the title in a lighter ink.
    ///   - tone: A dot before the overline when the state needs attention.
    ///   - bars: The session's structure, drawn as a small glyph before the chevron; none draws
    ///     nothing. The glyph gives way to the text at the accessibility sizes, where the strip
    ///     takes one line.
    ///   - accessibilityLabel: The sentence VoiceOver reads for the whole strip.
    ///   - accessibilityValue: What VoiceOver adds after it, such as the reason the dot is there.
    ///   - action: What a tap opens. Without one the strip is a plain label with no chevron.
    public init(
        overline: String, title: String, suffix: String? = nil, tone: StatusTone? = nil,
        bars: [StructureChart.Bar] = [], accessibilityLabel: String, accessibilityValue: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.overline = overline
        self.title = title
        self.suffix = suffix
        self.tone = tone
        self.bars = bars
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityValue = accessibilityValue
        self.action = action
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    ///
    /// VoiceOver and XCTest read the strip as one element, the sentence written for it with its
    /// value, through a representation: `accessibilityElement(children: .ignore)` on the button
    /// still left its texts, and a button holding them, in the tree.
    public var body: some View {
        if let action {
            Button(action: action) { label(isInteractive: true) }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: outline)
                .accessibilityRepresentation {
                    Button(action: action) { Text(verbatim: accessibilityLabel) }
                        .modifier(StripValue(value: accessibilityValue))
                }
        } else {
            label(isInteractive: false)
                .glassEffect(.regular, in: outline)
                .accessibilityRepresentation {
                    Text(verbatim: accessibilityLabel)
                        .modifier(StripValue(value: accessibilityValue))
                }
        }
    }

    private func label(isInteractive: Bool) -> some View {
        HStack(spacing: BorealTokens.Spacing.smMd) {
            lines
                .frame(maxWidth: .infinity, alignment: .leading)
            if !bars.isEmpty, !Self.isCompact(at: dynamicTypeSize) {
                StructureChart(bars: bars, style: .glyph)
            }
            if isInteractive {
                Image(systemName: "chevron.forward")
                    .font(BorealTextStyle.footnote.font.weight(BorealTokens.Weight.semibold))
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, BorealTokens.Spacing.xsPlus)
        .padding(.leading, BorealTokens.Spacing.medium)
        .padding(.trailing, BorealTokens.Spacing.smMd)
        .frame(minHeight: ComponentMetrics.minimumHitTarget + BorealTokens.Spacing.small)
        .contentShape(outline)
    }

    /// The overline over the title; at the accessibility sizes, one line.
    @ViewBuilder private var lines: some View {
        if Self.isCompact(at: dynamicTypeSize) {
            // The overline and the title on one line when both fit, else the title alone, cut short
            // if it must: the session is what the strip is for, and the sheet it opens says the rest.
            ViewThatFits(in: .horizontal) {
                compactLine(overlineAndTitle)
                compactLine(titleLine)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: BorealTokens.Spacing.xsPlus) {
                    if let tone {
                        StatusDot(tone: tone)
                    }
                    Text(verbatim: overline)
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
                Text(titleLine)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// One line of the compact strip, after the status dot when the state needs attention.
    private func compactLine(_ line: AttributedString) -> some View {
        HStack(spacing: BorealTokens.Spacing.xsPlus) {
            if let tone {
                StatusDot(tone: tone)
            }
            Text(line)
                .lineLimit(1)
        }
    }

    /// The overline and the title set on one line, the overline in its own lighter ink.
    private var overlineAndTitle: AttributedString {
        var line = StyledLine.make([
            StyledLine.Part(
                overline + ComponentMetrics.inlineSeparator, color: BorealTokens.Colors.onSurfaceVariant,
                style: .caption)
        ])
        line.append(titleLine)
        return line
    }

    private var titleLine: AttributedString {
        var parts = [
            StyledLine.Part(
                title, color: BorealTokens.Colors.onSurface, style: .subheadline, weight: BorealTokens.Weight.semibold)
        ]
        if let suffix, !suffix.isEmpty {
            parts.append(
                StyledLine.Part(
                    ComponentMetrics.inlineSeparator + suffix, color: BorealTokens.Colors.onSurfaceVariant,
                    style: .subheadline))
        }
        return StyledLine.make(parts)
    }

    /// Whether the strip is drawn on one line: at the accessibility sizes, where its two lines and
    /// the composer under it would take a third of the screen from the thread. What is cut stays
    /// in the spoken sentence, which the caller writes whole.
    static func isCompact(at size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize
    }

    /// A capsule at one line, the same corner once the text wraps to several.
    private var outline: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: ComponentMetrics.chromeRadius + BorealTokens.Spacing.extraSmall, style: .continuous)
    }
}

/// The floating foot of a thread: an optional control over the Today strip and the composer, in
/// one glass container so the pieces of system glass sample and blend as one group.
///
/// The accessory sits at the trailing edge above the strip, such as the way down to the latest
/// messages: in the dock it floats over the gutter the dock already claims, where an overlay on
/// the transcript would cover the text being read.
///
/// ```swift
/// thread.safeAreaInset(edge: .bottom) { ThreadDock { strip } composer: { composer } }
/// thread.safeAreaInset(edge: .bottom) { ThreadDock { jumpButton } strip: { strip } composer: { composer } }
/// ```
public struct ThreadDock<Accessory: View, Strip: View, Composer: View>: View {
    private let accessory: Accessory
    private let strip: Strip
    private let composer: Composer

    /// Creates a dock from a trailing accessory, a strip and a composer.
    public init(
        @ViewBuilder accessory: () -> Accessory, @ViewBuilder strip: () -> Strip,
        @ViewBuilder composer: () -> Composer
    ) {
        self.accessory = accessory()
        self.strip = strip()
        self.composer = composer()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        GlassEffectContainer(spacing: BorealTokens.Spacing.small) {
            VStack(spacing: BorealTokens.Spacing.small) {
                accessory
                    .frame(maxWidth: .infinity, alignment: .trailing)
                strip
                composer
            }
            .environment(\.isInGlassGroup, true)
        }
        .padding(.horizontal, BorealTokens.Spacing.smMd)
        .padding(.bottom, BorealTokens.Spacing.small)
    }
}

extension ThreadDock where Accessory == EmptyView {
    /// Creates a dock from a strip and a composer, with no accessory.
    public init(@ViewBuilder strip: () -> Strip, @ViewBuilder composer: () -> Composer) {
        self.init(accessory: { EmptyView() }, strip: strip, composer: composer)
    }
}

/// The value VoiceOver reads after the strip's sentence, when there is one.
private struct StripValue: ViewModifier {
    let value: String?

    func body(content: Content) -> some View {
        if let value, !value.isEmpty {
            content.accessibilityValue(Text(verbatim: value))
        } else {
            content
        }
    }
}

#if DEBUG
    #Preview("Today strip") {
        ComponentSamples.strips.padding().background(BorealTokens.Colors.surface)
    }
#endif
