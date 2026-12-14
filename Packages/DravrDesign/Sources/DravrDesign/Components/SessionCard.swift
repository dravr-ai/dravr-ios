// ABOUTME: The structured blocks a thread or a plan sheet shows: a session card, the rows of figures in it, a status line.
// ABOUTME: Cards are opaque Boreal content; a row puts its value under its label at the accessibility text sizes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A label and the figure that goes with it: a step and its duration, a metric and its value.
///
/// Side by side at the ordinary text sizes, the value under the label at the accessibility sizes.
///
/// ```swift
/// MetricRow(step.label, value: step.durationAndZone, detail: step.note)
/// ```
public struct MetricRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let label: String
    private let detail: String?
    private let value: String?
    private let isEmphasised: Bool

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - label: What the figure measures.
    ///   - value: The figure, already formatted with its unit; it is set in the number face. A row
    ///     with no figure (a step the plan gives no length, distance or zone) draws no value column.
    ///   - detail: A second line under the label.
    ///   - isEmphasised: Sets the label semibold, for the row a card is about.
    public init(_ label: String, value: String?, detail: String? = nil, isEmphasised: Bool = false) {
        self.label = label
        self.detail = detail
        self.value = value.flatMap { $0.isEmpty ? nil : $0 }
        self.isEmphasised = isEmphasised
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    labels
                    figure
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.smMd) {
                    labels
                    Spacer(minLength: 0)
                    figure.multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.vertical, BorealTokens.Spacing.small)
        .frame(minHeight: ComponentMetrics.minimumHitTarget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: StyledLine.spoken([label, detail])))
        .accessibilityValue(Text(verbatim: value ?? ""))
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(verbatim: label)
                .borealText(.callout)
                .fontWeight(isEmphasised ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
                .foregroundStyle(BorealTokens.Colors.onSurface)
            if let detail, !detail.isEmpty {
                Text(verbatim: detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    @ViewBuilder private var figure: some View {
        if let value {
            Text(verbatim: value)
                .borealNumber(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
    }
}

/// A dot and the sentence that says what it means: where a session lives, whether a sync is late.
///
/// The sentence is laid out at its full height wherever the line sits, so a list row or a form
/// footer that does not measure it again when the text size changes never cuts it.
///
/// ```swift
/// StatusLine(syncSentence, tone: .warning)
/// ```
public struct StatusLine: View {
    private let text: String
    private let tone: StatusTone

    /// Creates a status line. The sentence carries the meaning; the dot only repeats it in colour.
    public init(_ text: String, tone: StatusTone) {
        self.text = text
        self.tone = tone
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            StatusDot(tone: tone)
            Text(verbatim: text)
                .borealText(.footnote)
                .fontWeight(Self.weight(for: tone))
                .foregroundStyle(Self.ink(for: tone))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// The sentence's ink: a state that waits on someone or has failed is set in the full ink, so
    /// it stands out from the settled states beside it; the others keep the secondary ink.
    static func ink(for tone: StatusTone) -> Color {
        needsAttention(tone) ? BorealTokens.Colors.onSurface : BorealTokens.Colors.onSurfaceVariant
    }

    /// The sentence's weight: semibold for a state that waits on someone or has failed.
    static func weight(for tone: StatusTone) -> Font.Weight {
        needsAttention(tone) ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal
    }

    private static func needsAttention(_ tone: StatusTone) -> Bool {
        switch tone {
        case .warning, .error: true
        case .neutral, .success: false
        }
    }
}

/// A planned session as a card: what it is, how long, and its steps as rows of figures.
///
/// The card is content: opaque, with a hairline, never glass. A hairline is drawn between its rows.
///
/// ```swift
/// SessionCard(title: day.workout, overline: dayLabel, detail: durationAndSport, status: nil) {
///     ForEach(steps) { MetricRow($0.label, value: $0.figure) }
/// }
/// ```
public struct SessionCard<Rows: View>: View {
    private let overline: String?
    private let title: String
    private let detail: String?
    private let status: (text: String, tone: StatusTone)?
    private let rows: Rows

    /// Creates a session card.
    ///
    /// - Parameters:
    ///   - title: The session in the plan's own words.
    ///   - overline: A short line over the title: the day, who proposed it.
    ///   - detail: The line under the title: sport, duration, intensity.
    ///   - status: A status line at the foot of the card, with its tone.
    ///   - rows: The session's rows, usually `MetricRow`s.
    public init(
        title: String, overline: String? = nil, detail: String? = nil, status: (text: String, tone: StatusTone)? = nil,
        @ViewBuilder rows: () -> Rows
    ) {
        self.overline = overline
        self.title = title
        self.detail = detail
        self.status = status
        self.rows = rows()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            Group(subviews: rows) { subviews in
                ForEach(subviews) { row in
                    Hairline()
                    row
                }
            }
            if let status {
                Hairline()
                StatusLine(status.text, tone: status.tone)
                    .padding(.vertical, BorealTokens.Spacing.smPlus)
            }
        }
        .padding(.horizontal, BorealTokens.Spacing.mdMinus)
        .frame(maxWidth: .infinity, alignment: .leading)
        .borealCard()
        .accessibilityElement(children: .contain)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            if let overline, !overline.isEmpty {
                Text(verbatim: overline)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
            Text(verbatim: title)
                .borealText(.callout)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            if let detail, !detail.isEmpty {
                Text(verbatim: detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
        .padding(.vertical, BorealTokens.Spacing.smMd)
    }
}

extension SessionCard where Rows == EmptyView {
    /// Creates a session card with no rows: a rest day, or a session whose steps the plan does not give.
    public init(
        title: String, overline: String? = nil, detail: String? = nil, status: (text: String, tone: StatusTone)? = nil
    ) {
        self.init(title: title, overline: overline, detail: detail, status: status) { EmptyView() }
    }
}

#if DEBUG
    #Preview("Session card") {
        ComponentSamples.cards.padding().background(BorealTokens.Colors.surface)
    }
#endif
