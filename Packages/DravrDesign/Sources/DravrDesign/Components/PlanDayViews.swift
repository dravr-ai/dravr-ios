// ABOUTME: The blocks of the Today and Week sheet: an item of the day's timeline, a session over its steps, a week day.
// ABOUTME: Flat Boreal content on the sheet's glass; each restacks at the accessibility sizes so its text is never cut.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// An item of the day's timeline: something done, under a filled check, something still to
/// come, under a hollow ring and in the heavier weight, or something only noted, under a small
/// muted ring; then what it is, and when.
///
/// The time sits after the text at the ordinary text sizes and under it at the accessibility sizes,
/// where the marker grows with the text. An item with no time leaves the time column empty.
///
/// ```swift
/// TimelineRow(activityLine, time: startTime, accessibilityLabel: doneSentence)
/// TimelineRow(day.workout, time: nil, state: .upcoming, accessibilityLabel: comingUpSentence)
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

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - text: What was done, or what is to come.
    ///   - time: When, already formatted; set in the number face. `nil` leaves the column empty.
    ///   - state: Done or still to come; done unless said.
    ///   - accessibilityLabel: The sentence VoiceOver reads, which says whether the item is done or
    ///     to come: the marker that shows it is hidden from VoiceOver.
    public init(_ text: String, time: String?, state: State = .done, accessibilityLabel: String) {
        self.text = text
        self.time = time
        self.state = state
        self.accessibilityLabel = accessibilityLabel
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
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
        }
        .frame(minHeight: ComponentMetrics.minimumHitTarget)
        // The element is the whole row, and static text: a row with no trait was read as a control
        // and held to the touch target of its text's own frame.
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityLabel))
        .accessibilityValue(Text(verbatim: time ?? ""))
        .accessibilityAddTraits(.isStaticText)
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

/// A planned session on the sheet: a hairline when something comes before it, its title, the lines
/// of facts under it, a lead such as its structure chart, then its steps.
///
/// The steps are flat rows with a faint hairline between them; the section is content on the sheet,
/// never a card and never glass. The leading hairline separates the section from what is above it,
/// so a section at the top of the sheet goes without one rather than drawing a rule under the bar.
///
/// ```swift
/// SessionSection(title: day.workout, detail: durationAndIntensity, notes: whereItLives, showsLeadingRule: hasTimeline) {
///     StructureChart(bars: bars, accessibilityLabel: spoken)
/// } rows: {
///     ForEach(blocks) { MetricRow($0.label, value: $0.figure) }
/// }
/// ```
public struct SessionSection<Lead: View, Rows: View>: View {
    private let title: String
    private let detail: String?
    private let notes: [String]
    private let showsLeadingRule: Bool
    private let lead: Lead
    private let rows: Rows

    /// Creates a section.
    ///
    /// - Parameters:
    ///   - title: The session in the plan's own words; VoiceOver reaches it as a heading.
    ///   - detail: The facts under the title: duration, intensity.
    ///   - notes: Further lines under the facts, each its own line: where the session lives.
    ///   - showsLeadingRule: Whether a hairline separates the section from what comes before it.
    ///   - lead: What sits between the facts and the steps, such as the structure chart.
    ///   - rows: The session's steps, usually `MetricRow`s.
    public init(
        title: String, detail: String? = nil, notes: [String] = [], showsLeadingRule: Bool = true,
        @ViewBuilder lead: () -> Lead, @ViewBuilder rows: () -> Rows
    ) {
        self.title = title
        self.detail = detail
        self.notes = notes
        self.showsLeadingRule = showsLeadingRule
        self.lead = lead()
        self.rows = rows()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsLeadingRule {
                Hairline()
                    .padding(.bottom, BorealTokens.Spacing.medium)
            }
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: title)
                    .borealText(.title2)
                    .fontWeight(BorealTokens.Weight.bold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                if let detail, !detail.isEmpty {
                    fact(detail)
                }
                ForEach(notes, id: \.self) { fact($0) }
            }
            .padding(.bottom, BorealTokens.Spacing.small)
            lead
            Group(subviews: rows) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        Hairline()
                    }
                    row
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func fact(_ text: String) -> some View {
        Text(verbatim: text)
            .borealText(.footnote)
            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
    }
}

extension SessionSection where Lead == EmptyView {
    /// Creates a section with no lead.
    public init(
        title: String, detail: String? = nil, notes: [String] = [], showsLeadingRule: Bool = true,
        @ViewBuilder rows: () -> Rows
    ) {
        self.init(
            title: title, detail: detail, notes: notes, showsLeadingRule: showsLeadingRule, lead: { EmptyView() },
            rows: rows)
    }
}

extension SessionSection where Lead == EmptyView, Rows == EmptyView {
    /// Creates a section with no steps: a session whose steps the plan does not give.
    public init(title: String, detail: String? = nil, notes: [String] = [], showsLeadingRule: Bool = true) {
        self.init(title: title, detail: detail, notes: notes, showsLeadingRule: showsLeadingRule) { EmptyView() }
    }
}

/// One day of the week: its weekday and number, what the plan holds on it, what was recorded, and a status.
///
/// Today's row is raised as a card and its stamp is set in the primary colour. At the accessibility
/// sizes the stamp moves above the day's text, which then takes the whole width.
///
/// ```swift
/// WeekDayRow(weekday: "Sat", day: "28", spokenDate: "Saturday, November 28", todayLabel: "Today",
///            lines: [.init(sessionLine)], details: [recordedLine], status: "done")
/// ```
public struct WeekDayRow: View {
    /// One line of what the plan holds on the day.
    public struct Line: Hashable, Sendable {
        let text: String
        let suffix: String?
        let isMuted: Bool

        /// Creates a line. A muted line (rest, nothing planned) is set in the secondary ink.
        public init(_ text: String, isMuted: Bool = false) {
            self.text = text
            self.suffix = nil
            self.isMuted = isMuted
        }

        /// Creates a session's line: its title, and a short fact such as its length set after it in
        /// the secondary ink, the way the Today strip sets one.
        public init(title: String, suffix: String?) {
            self.text = title
            self.suffix = suffix.flatMap { $0.isEmpty ? nil : $0 }
            self.isMuted = false
        }

        /// The line as VoiceOver reads it: the title, then the suffix.
        var spoken: String {
            StyledLine.spoken([text, suffix])
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .callout) private var stampWidth = ComponentMetrics.dayStampWidth
    private let weekday: String
    private let day: String
    private let spokenDate: String
    private let todayLabel: String?
    private let lines: [Line]
    private let details: [String]
    private let status: String?

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - weekday: The weekday, abbreviated in the reader's language.
    ///   - day: The day of the month.
    ///   - spokenDate: The date as VoiceOver reads it, in full.
    ///   - todayLabel: The word for today, given only on today's row, which it raises as a card.
    ///   - lines: What the plan holds on the day, one line per session.
    ///   - details: What was recorded on the day, one line per workout.
    ///   - status: A short settled state after the lines, such as "done", with a success dot.
    public init(
        weekday: String, day: String, spokenDate: String, todayLabel: String? = nil, lines: [Line],
        details: [String] = [], status: String? = nil
    ) {
        self.weekday = weekday
        self.day = day
        self.spokenDate = spokenDate
        self.todayLabel = todayLabel
        self.lines = lines
        self.details = details
        self.status = status
    }

    private var isToday: Bool {
        todayLabel != nil
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        content
            .padding(.vertical, isToday ? BorealTokens.Spacing.smPlus : BorealTokens.Spacing.small)
            .padding(.horizontal, BorealTokens.Spacing.extraSmall)
            .frame(minHeight: ComponentMetrics.weekRowHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isToday {
                    Color.clear.borealCard()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
    }

    @ViewBuilder private var content: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.xsPlus) {
                    weekdayText
                    dayText
                }
                texts
                statusLine
            }
        } else {
            HStack(alignment: .center, spacing: BorealTokens.Spacing.smMd) {
                VStack(spacing: 0) {
                    weekdayText
                    dayText
                }
                .frame(width: stampWidth)
                texts.frame(maxWidth: .infinity, alignment: .leading)
                statusLine
            }
        }
    }

    private var weekdayText: some View {
        Text(verbatim: weekday)
            .borealText(.caption)
            .fontWeight(isToday ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
            .foregroundStyle(isToday ? BorealTokens.Colors.primary : BorealTokens.Colors.outline)
    }

    private var dayText: some View {
        Text(verbatim: day)
            .borealNumber(.callout, weight: isToday ? .medium : .regular)
            .foregroundStyle(isToday ? BorealTokens.Colors.primary : BorealTokens.Colors.onSurface)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(styled(line))
            }
            ForEach(Array(details.enumerated()), id: \.offset) { _, detail in
                Text(verbatim: detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    /// A line in one run, or two: the title in the line's ink, then its suffix in the secondary ink.
    private func styled(_ line: Line) -> AttributedString {
        var parts = [
            StyledLine.Part(
                line.text, color: line.isMuted ? BorealTokens.Colors.onSurfaceVariant : BorealTokens.Colors.onSurface,
                style: .callout,
                weight: isToday && !line.isMuted ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
        ]
        if let suffix = line.suffix {
            parts.append(
                StyledLine.Part(
                    ComponentMetrics.inlineSeparator + suffix, color: BorealTokens.Colors.onSurfaceVariant,
                    style: .callout))
        }
        return StyledLine.make(parts)
    }

    @ViewBuilder private var statusLine: some View {
        if let status, !status.isEmpty {
            StatusLine(status, tone: .success)
                .padding(.trailing, BorealTokens.Spacing.small)
        }
    }

    /// The date first, then whether it is today, the plan's lines, the recorded workouts and the status.
    var spoken: String {
        StyledLine.spoken([spokenDate, todayLabel] + lines.map(\.spoken) + details + [status])
    }
}

/// The faint hairline between flat rows of content.
public struct Hairline: View {
    /// Creates a hairline.
    public init() {}

    /// The view: one point of the faint ghost border, hidden from VoiceOver.
    public var body: some View {
        Rectangle()
            .fill(BorealTokens.Colors.ghostBorderFaint)
            .frame(height: ComponentMetrics.hairline)
            .accessibilityHidden(true)
    }
}

#if DEBUG
    #Preview("Plan day") {
        ScrollView { ComponentSamples.planDay.padding() }.background(BorealTokens.Colors.surface)
    }
#endif
