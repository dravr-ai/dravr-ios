// ABOUTME: The structure of a session drawn as bars: width is how long a step lasts, height and colour tell work from ease.
// ABOUTME: Full width on the Today sheet, a small glyph in the Today strip; bars come from the plan's steps, never from here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A session's structure as a row of bars.
///
/// Each bar is one step, as wide as it lasts. The work of the session stands tall in the accent;
/// the ease around it sits low in the muted ink, so a set of intervals reads as effort, recovery,
/// effort. Which step is work is the caller's call, made from the plan's steps; this view only
/// draws. As a chart it is spoken with the sentence the caller writes, and as the strip's glyph it
/// is decoration beside a label that already says everything.
///
/// ```swift
/// StructureChart(bars: bars, accessibilityLabel: spokenStructure)
/// StructureChart(bars: bars, style: .glyph)
/// ```
public struct StructureChart: View {
    /// One step of the session.
    public struct Bar: Equatable, Sendable {
        /// How long the step lasts, in seconds; a step with none has no bar to draw.
        public let seconds: Int
        /// Whether the step is the work of the session rather than the ease around it.
        public let isWork: Bool

        /// Creates a bar.
        public init(seconds: Int, isWork: Bool) {
            self.seconds = seconds
            self.isWork = isWork
        }
    }

    /// How large the bars are drawn.
    public enum Style: Sendable {
        /// The chart on the sheet: the full width, as tall as a line of text and a half.
        case chart
        /// The strip's glyph: a small fixed picture.
        case glyph
    }

    @ScaledMetric(relativeTo: .body) private var chartHeight = ComponentMetrics.structureChartHeight
    private let bars: [Bar]
    private let style: Style
    private let accessibilityLabel: String?

    /// Creates a chart.
    ///
    /// - Parameters:
    ///   - bars: The steps in the order they are done.
    ///   - style: The chart, or the strip's glyph.
    ///   - accessibilityLabel: The sentence VoiceOver reads for the chart; ignored for the glyph,
    ///     which VoiceOver skips.
    public init(bars: [Bar], style: Style = .chart, accessibilityLabel: String? = nil) {
        self.bars = bars
        self.style = style
        self.accessibilityLabel = accessibilityLabel
    }

    /// The view, drawn for the appearance and the layout direction it is in.
    public var body: some View {
        switch style {
        case .chart:
            canvas
                .frame(height: chartHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: accessibilityLabel ?? ""))
                .accessibilityAddTraits(.isImage)
        case .glyph:
            canvas
                .frame(width: ComponentMetrics.structureGlyphWidth, height: ComponentMetrics.structureGlyphHeight)
                .accessibilityHidden(true)
        }
    }

    private var canvas: some View {
        Canvas { context, size in
            for frame in Self.frames(of: bars, in: size, gap: gap) {
                let shape = Path(roundedRect: frame.rect, cornerRadius: BorealTokens.Radius.medium)
                context.fill(
                    shape, with: .color(frame.isWork ? BorealTokens.Colors.primary : BorealTokens.Colors.outlineVariant)
                )
            }
        }
    }

    private var gap: CGFloat {
        style == .glyph ? ComponentMetrics.structureGlyphGap : ComponentMetrics.structureChartGap
    }

    /// A bar placed in the chart's space.
    struct Frame: Equatable {
        let rect: CGRect
        let isWork: Bool
    }

    /// Where each bar goes in `size`: widths share what the gaps leave in proportion to their
    /// seconds, work fills the height, ease sits on the baseline at a fixed share of it. Bars with
    /// no length are skipped, and nothing is drawn when no bar has one.
    static func frames(of bars: [Bar], in size: CGSize, gap: CGFloat) -> [Frame] {
        let drawn = bars.filter { $0.seconds > 0 }
        let total = drawn.reduce(0) { $0 + $1.seconds }
        guard total > 0, size.width > 0, size.height > 0 else {
            return []
        }
        let room = max(size.width - gap * CGFloat(drawn.count - 1), 0)
        var offset: CGFloat = 0
        return drawn.map { bar in
            let width = room * CGFloat(bar.seconds) / CGFloat(total)
            let height = bar.isWork ? size.height : size.height * ComponentMetrics.structureEaseShare
            defer { offset += width + gap }
            return Frame(
                rect: CGRect(x: offset, y: size.height - height, width: width, height: height), isWork: bar.isWork)
        }
    }
}

#if DEBUG
    #Preview("Structure chart") {
        ComponentSamples.structure.padding().background(BorealTokens.Colors.surface)
    }
#endif
