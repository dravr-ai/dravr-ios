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
    ///     nothing. The glyph gives way to the text at the accessibility sizes.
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
    public var body: some View {
        if let action {
            // One element with the sentence written for it: the label's own texts stay out of the
            // tree, so it keeps the button's trait and its tap by naming them.
            Button(action: action) { label(isInteractive: true) }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: outline)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { action() }
                .accessibilityLabel(Text(verbatim: accessibilityLabel))
                .accessibilityValue(Text(verbatim: accessibilityValue ?? ""))
        } else {
            label(isInteractive: false)
                .glassEffect(.regular, in: outline)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: accessibilityLabel))
                .accessibilityValue(Text(verbatim: accessibilityValue ?? ""))
        }
    }

    private func label(isInteractive: Bool) -> some View {
        HStack(spacing: BorealTokens.Spacing.smMd) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: BorealTokens.Spacing.xsPlus) {
                    if let tone {
                        StatusDot(tone: tone)
                    }
                    Text(verbatim: overline)
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .lineLimit(Self.lineLimit(at: dynamicTypeSize))
                }
                Text(titleLine)
                    .lineLimit(Self.lineLimit(at: dynamicTypeSize))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !bars.isEmpty, !dynamicTypeSize.isAccessibilitySize {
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

    /// At the accessibility sizes each of the strip's two lines takes at most as many lines as any
    /// row's text does, so with the composer under it the dock leaves most of the screen to the
    /// thread. What is cut stays in the spoken sentence, which the caller writes whole.
    static func lineLimit(at size: DynamicTypeSize) -> Int? {
        size.isAccessibilitySize ? ComponentMetrics.titleLineLimitAccessible : nil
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

#if DEBUG
    #Preview("Today strip") {
        ComponentSamples.strips.padding().background(BorealTokens.Colors.surface)
    }
#endif
