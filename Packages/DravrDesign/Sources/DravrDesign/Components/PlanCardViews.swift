// ABOUTME: The blocks of the plan card in a reply: a label chip, a date with its entries, one entry under it.
// ABOUTME: Content inside the card's one surface; each restacks at the accessibility sizes so its text is never cut.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A short label in a capsule: a phase of the season, where a session's evidence stands, a warning.
///
/// The text wraps inside the capsule when it is longer than the line, so the largest text sizes
/// never cut it. A chip that opens something is wrapped in a `Button` by the caller, which gives it
/// the touch target; the chip is only the look.
///
/// ```swift
/// LabelChip("Build · 6 wk", tone: .accent, spoken: "Build, 6 weeks, now")
/// ```
public struct LabelChip: View {
    /// What the chip's colour says.
    public enum Tone: Sendable, Equatable {
        /// A fact: where the evidence stands.
        case neutral
        /// The one to look at: the phase covering today.
        case accent
        /// Something to weigh: a session outside the evidence.
        case warning
    }

    private let text: String
    private let tone: Tone
    private let spoken: String?

    /// Creates a chip.
    ///
    /// - Parameters:
    ///   - text: What the chip says.
    ///   - tone: What its colour says.
    ///   - spoken: What VoiceOver says when it is not the text.
    public init(_ text: String, tone: Tone = .neutral, spoken: String? = nil) {
        self.text = text
        self.tone = tone
        self.spoken = spoken
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Text(verbatim: text)
            .borealText(.caption)
            .fontWeight(tone == .neutral ? BorealTokens.Weight.normal : BorealTokens.Weight.medium)
            .foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, BorealTokens.Spacing.extraSmall)
            .padding(.horizontal, BorealTokens.Spacing.smPlus)
            .background(fill, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken ?? text))
    }

    private var ink: Color {
        switch tone {
        case .neutral: BorealTokens.Colors.onSurfaceVariant
        case .accent: BorealTokens.Colors.onPrimaryContainer
        case .warning: BorealTokens.Colors.onWarningContainer
        }
    }

    private var fill: Color {
        switch tone {
        case .neutral: BorealTokens.Colors.surfaceContainerLow
        case .accent: BorealTokens.Colors.primaryContainer
        case .warning: BorealTokens.Colors.warning.opacity(Self.warningWash)
        }
    }

    /// The share of the warning colour the chip washes its capsule with, so its ink stays readable.
    private static let warningWash = 0.18
}

/// A ``LabelChip`` that opens something: the same capsule in a button of at least the smallest
/// touch target, whose capsule stays its own size.
///
/// ```swift
/// LabelChipButton("Coaching convention") { showEvidence() }
/// ```
public struct LabelChipButton: View {
    private let text: String
    private let action: () -> Void

    /// Creates a chip that runs `action` when tapped.
    public init(_ text: String, action: @escaping () -> Void) {
        self.text = text
        self.action = action
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Button(action: action) {
            LabelChip(text)
                .frame(minHeight: ComponentMetrics.minimumHitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
    }
}

/// A date of the plan card and what the plan holds on it: the weekday over the day of the month,
/// then each entry of the date beside it.
///
/// At the accessibility sizes the stamp moves above the entries, which then take the whole width.
/// The stamp is hidden from VoiceOver: the first entry says the date in full.
///
/// ```swift
/// PlanCardDate(weekday: "Tue", day: "24") {
///     PlanCardEntry(title: "Threshold", facts: "1h 5m · threshold", spoken: spoken) { chips }
/// }
/// ```
public struct PlanCardDate<Entries: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .callout) private var stampWidth = ComponentMetrics.dayStampWidth
    private let weekday: String
    private let day: String
    private let entries: Entries

    /// Creates a date.
    ///
    /// - Parameters:
    ///   - weekday: The weekday, abbreviated in the reader's language.
    ///   - day: The day of the month.
    ///   - entries: What the plan holds on the date, usually `PlanCardEntry`s.
    public init(weekday: String, day: String, @ViewBuilder entries: () -> Entries) {
        self.weekday = weekday
        self.day = day
        self.entries = entries()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.xsPlus) {
                        weekdayText
                        dayText
                    }
                    .accessibilityHidden(true)
                    stackedEntries
                }
            } else {
                HStack(alignment: .top, spacing: BorealTokens.Spacing.smMd) {
                    VStack(spacing: 0) {
                        weekdayText
                        dayText
                    }
                    .frame(width: stampWidth)
                    .accessibilityHidden(true)
                    stackedEntries
                }
            }
        }
        .padding(.vertical, BorealTokens.Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stackedEntries: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.smMd) {
            entries
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var weekdayText: some View {
        Text(verbatim: weekday)
            .borealText(.caption)
            .foregroundStyle(BorealTokens.Colors.outline)
    }

    private var dayText: some View {
        Text(verbatim: day)
            .borealNumber(.callout)
            .foregroundStyle(BorealTokens.Colors.onSurface)
    }
}

/// One entry of a date: its title and its facts, then whatever hangs under it (chips, steps, fuel).
///
/// The title and facts are one VoiceOver element that says the whole entry, so a reader hears the
/// session before anything attached to it. A rest entry is set in the secondary ink.
///
/// ```swift
/// PlanCardEntry(title: "Rest", facts: nil, isRest: true, spoken: "Friday, Rest") {}
/// ```
public struct PlanCardEntry<Detail: View>: View {
    private let title: String
    private let facts: String?
    private let isRest: Bool
    private let spoken: String
    private let detail: Detail

    /// Creates an entry.
    ///
    /// - Parameters:
    ///   - title: The session in the plan's own words, or the word for a rest entry.
    ///   - facts: The line under the title: its length and its intensity.
    ///   - isRest: Whether the entry is a rest entry.
    ///   - spoken: The entry as VoiceOver reads it.
    ///   - detail: What hangs under the entry.
    public init(
        title: String, facts: String?, isRest: Bool = false, spoken: String, @ViewBuilder detail: () -> Detail
    ) {
        self.title = title
        self.facts = facts
        self.isRest = isRest
        self.spoken = spoken
        self.detail = detail()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.xsPlus) {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: title)
                    .borealText(.callout)
                    .fontWeight(isRest ? BorealTokens.Weight.normal : BorealTokens.Weight.semibold)
                    .foregroundStyle(isRest ? BorealTokens.Colors.onSurfaceVariant : BorealTokens.Colors.onSurface)
                if let facts, !facts.isEmpty {
                    Text(verbatim: facts)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            detail
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension PlanCardEntry where Detail == EmptyView {
    /// Creates an entry with nothing under it.
    public init(title: String, facts: String?, isRest: Bool = false, spoken: String) {
        self.init(title: title, facts: facts, isRest: isRest, spoken: spoken) { EmptyView() }
    }
}
