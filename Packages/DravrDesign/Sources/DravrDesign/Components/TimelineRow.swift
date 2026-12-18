// ABOUTME: An item of the Today sheet's timeline: its marker, what it is and when; a button when the person can act on it.
// ABOUTME: Flat Boreal content on the sheet's glass; the time moves under the text at the accessibility sizes so it is never cut.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// An item of the day's timeline: something done, under a filled check, something still to
/// come, under a hollow ring and in the heavier weight, or something only noted, under a small
/// muted ring; then what it is, and when.
///
/// The time sits after the text at the ordinary text sizes and under it at the accessibility sizes,
/// where the marker grows with the text. An item with no time leaves the time column empty. An
/// item the person can act on, such as a check-in to answer, is a button the width of the row,
/// with a chevron at its end.
///
/// ```swift
/// TimelineRow(activityLine, time: startTime, accessibilityLabel: doneSentence)
/// TimelineRow(day.workout, time: nil, state: .upcoming, accessibilityLabel: comingUpSentence)
/// TimelineRow(answerCheckIn, time: dueTime, state: .upcoming, accessibilityLabel: answerCheckIn) { open() }
/// ```
public struct TimelineRow: View {
    /// Whether the item is done or still to come.
    public enum State: Sendable, Equatable {
        /// Done: a filled check in the success colour.
        case done
        /// Still to come: a hollow ring in the primary colour, the text in the heavier weight.
        case upcoming
        /// Happened, or is asked, and the server does not say done: a small hollow ring in the
        /// muted ink, the text in the lighter ink. It claims neither a check nor a task to do.
        case noted
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .callout) private var markerSide = ComponentMetrics.timelineMarker
    @ScaledMetric(relativeTo: .callout) private var ringWidth = ComponentMetrics.upcomingRing
    @ScaledMetric(relativeTo: .callout) private var notedSide = ComponentMetrics.notedRing
    @ScaledMetric(relativeTo: .callout) private var notedWidth = ComponentMetrics.notedRingWidth
    private let text: String
    private let time: String?
    private let state: State
    private let accessibilityLabel: String
    private let accessibilityHint: String?
    private let action: (() -> Void)?

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - text: What was done, or what is to come.
    ///   - time: When, already formatted; set in the number face. `nil` leaves the column empty.
    ///   - state: Done or still to come; done unless said.
    ///   - accessibilityLabel: The sentence VoiceOver reads, which says whether the item is done or
    ///     to come: the marker that shows it is hidden from VoiceOver.
    ///   - accessibilityHint: What VoiceOver says a tap does, for a row with an action whose
    ///     sentence does not say it.
    ///   - action: What a tap on the row does. Without one the row is static text with no chevron.
    public init(
        _ text: String, time: String?, state: State = .done, accessibilityLabel: String,
        accessibilityHint: String? = nil, action: (() -> Void)? = nil
    ) {
        self.text = text
        self.time = time
        self.state = state
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
        self.action = action
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        if let action {
            // One element with the row's sentence, as a static row has: the button's own label
            // stays out of the tree, and the button keeps its trait and its tap.
            Button(action: action) { row(isInteractive: true) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: accessibilityLabel))
                .accessibilityValue(Text(verbatim: time ?? ""))
                .accessibilityHint(Text(verbatim: accessibilityHint ?? ""))
        } else {
            row(isInteractive: false)
                // The element is the whole row, and static text: a row with no trait was read as a
                // control and held to the touch target of its text's own frame.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: accessibilityLabel))
                .accessibilityValue(Text(verbatim: time ?? ""))
                .accessibilityAddTraits(.isStaticText)
        }
    }

    private func row(isInteractive: Bool) -> some View {
        HStack(
            alignment: dynamicTypeSize.isAccessibilitySize ? .firstTextBaseline : .center,
            spacing: BorealTokens.Spacing.smMd
        ) {
            marker
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    label
                    timeText(.footnote, ink: BorealTokens.Colors.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                label
                Spacer(minLength: 0)
                timeText(.caption, ink: BorealTokens.Colors.outline)
            }
            if isInteractive {
                Image(systemName: "chevron.forward")
                    .font(BorealTextStyle.footnote.font.weight(BorealTokens.Weight.semibold))
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: ComponentMetrics.minimumHitTarget)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var marker: some View {
        switch state {
        case .done:
            Circle()
                .fill(BorealTokens.Colors.success)
                .frame(width: markerSide, height: markerSide)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(BorealTextStyle.caption.font.weight(BorealTokens.Weight.bold))
                        .foregroundStyle(BorealTokens.Colors.onPrimary)
                }
                .accessibilityHidden(true)
        case .upcoming:
            Circle()
                .strokeBorder(BorealTokens.Colors.primary, lineWidth: ringWidth)
                .frame(width: markerSide, height: markerSide)
                .accessibilityHidden(true)
        case .noted:
            Circle()
                .strokeBorder(BorealTokens.Colors.outline, lineWidth: notedWidth)
                .frame(width: notedSide, height: notedSide)
                .frame(width: markerSide, height: markerSide)
                .accessibilityHidden(true)
        }
    }

    private var label: some View {
        Text(verbatim: text)
            .borealText(.callout)
            .fontWeight(state == .upcoming ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
            .foregroundStyle(state == .noted ? BorealTokens.Colors.onSurfaceVariant : BorealTokens.Colors.onSurface)
    }

    @ViewBuilder
    private func timeText(_ style: BorealTextStyle, ink: Color) -> some View {
        if let time, !time.isEmpty {
            Text(verbatim: time)
                .borealNumber(style)
                .foregroundStyle(ink)
        }
    }
}

#if DEBUG
    #Preview("Timeline rows") {
        ComponentSamples.timeline.padding().background(BorealTokens.Colors.surface)
    }
#endif
