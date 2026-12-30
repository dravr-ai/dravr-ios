// ABOUTME: The blocks of the Today and Week sheet: a session over its steps, or a day's headline, and a week day.
// ABOUTME: Flat Boreal content on the sheet's glass; each restacks at the accessibility sizes so its text is never cut.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A planned session on the sheet: a hairline when something comes before it, its title, the lines
/// of facts under it, a lead such as its structure chart, then its steps.
///
/// The steps are flat rows with a faint hairline between them; the section is content on the sheet,
/// never a card and never glass. The leading hairline separates the section from what is above it,
/// so a section at the top of the sheet goes without one rather than drawing a rule under the bar.
/// A day with no session that still has a headline, such as a rest day, is a section with a symbol
/// before its title and no steps.
///
/// ```swift
/// SessionSection(title: day.workout, detail: durationAndIntensity, notes: whereItLives, showsLeadingRule: hasTimeline) {
///     StructureChart(bars: bars, accessibilityLabel: spoken)
/// } rows: {
///     ForEach(blocks) { MetricRow($0.label, value: $0.figure) }
/// }
/// SessionSection(title: rest, symbol: "sofa.fill", detail: restDetail, showsLeadingRule: hasTimeline)
/// ```
public struct SessionSection<Lead: View, Rows: View>: View {
    private let title: String
    private let symbol: String?
    private let detail: String?
    private let notes: [String]
    private let showsLeadingRule: Bool
    private let open: (() -> Void)?
    private let lead: Lead
    private let rows: Rows

    /// Creates a section.
    ///
    /// - Parameters:
    ///   - title: The session in the plan's own words; VoiceOver reaches it as a heading.
    ///   - symbol: An SF Symbol set before the title in the primary colour, hidden from VoiceOver;
    ///     none for a session, whose title says what it is.
    ///   - detail: The facts under the title: duration, intensity.
    ///   - notes: Further lines under the facts, each its own line: where the session lives.
    ///   - showsLeadingRule: Whether a hairline separates the section from what comes before it.
    ///   - open: Opens the session. Its title and facts are then one button, with the mark of a row
    ///     that opens; the lead and the steps stay content VoiceOver reads on their own.
    ///   - lead: What sits between the facts and the steps, such as the structure chart.
    ///   - rows: The session's steps, usually `MetricRow`s.
    public init(
        title: String, symbol: String? = nil, detail: String? = nil, notes: [String] = [],
        showsLeadingRule: Bool = true, open: (() -> Void)? = nil,
        @ViewBuilder lead: () -> Lead, @ViewBuilder rows: () -> Rows
    ) {
        self.title = title
        self.symbol = symbol
        self.detail = detail
        self.notes = notes
        self.showsLeadingRule = showsLeadingRule
        self.open = open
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
            Group {
                if let open {
                    button(action: open)
                } else {
                    headline
                }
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

    /// The title and its facts.
    private var headline: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            heading
            if let detail, !detail.isEmpty {
                fact(detail)
            }
            ForEach(notes, id: \.self) { fact($0) }
        }
    }

    /// The headline as the button that opens the session, the whole width of the section.
    private func button(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: BorealTokens.Spacing.small) {
                headline.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(BorealTextStyle.caption.font)
                    .foregroundStyle(BorealTokens.Colors.outline)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: ComponentMetrics.minimumHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: StyledLine.spoken([title, detail] + notes)))
        .accessibilityAddTraits(.isHeader)
    }

    /// The title, after its symbol when it has one; the symbol takes the title's size.
    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.small) {
            if let symbol {
                Image(systemName: symbol)
                    .font(BorealTextStyle.title2.font)
                    .foregroundStyle(BorealTokens.Colors.primary)
                    .accessibilityHidden(true)
            }
            Text(verbatim: title)
                .borealText(.title2)
                .fontWeight(BorealTokens.Weight.bold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .accessibilityAddTraits(.isHeader)
        }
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
        title: String, symbol: String? = nil, detail: String? = nil, notes: [String] = [],
        showsLeadingRule: Bool = true, @ViewBuilder rows: () -> Rows
    ) {
        self.init(
            title: title, symbol: symbol, detail: detail, notes: notes, showsLeadingRule: showsLeadingRule,
            lead: { EmptyView() }, rows: rows)
    }
}

extension SessionSection where Lead == EmptyView, Rows == EmptyView {
    /// Creates a section with no steps: a session whose steps the plan does not give, or a day's
    /// headline, such as rest, under its symbol.
    public init(
        title: String, symbol: String? = nil, detail: String? = nil, notes: [String] = [],
        showsLeadingRule: Bool = true
    ) {
        self.init(title: title, symbol: symbol, detail: detail, notes: notes, showsLeadingRule: showsLeadingRule) {
            EmptyView()
        }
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
    private let open: ((Int) -> Void)?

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
    ///   - open: Opens the session a line names, by the line's index. Each line that is not muted is then
    ///     a button of its own, which VoiceOver reads after the date.
    public init(
        weekday: String, day: String, spokenDate: String, todayLabel: String? = nil, lines: [Line],
        details: [String] = [], status: String? = nil, open: ((Int) -> Void)? = nil
    ) {
        self.weekday = weekday
        self.day = day
        self.spokenDate = spokenDate
        self.todayLabel = todayLabel
        self.lines = lines
        self.details = details
        self.status = status
        self.open = open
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
            .accessibilityElement(children: opens ? .contain : .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
    }

    /// Whether a line of the row opens a session.
    private var opens: Bool {
        open != nil && lines.contains { !$0.isMuted }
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
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                if let open, !line.isMuted {
                    button(line) { open(index) }
                } else {
                    Text(styled(line))
                }
            }
            ForEach(Array(details.enumerated()), id: \.offset) { _, detail in
                Text(verbatim: detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    /// A line that opens its session, the whole width of the row, with the mark of a row that opens.
    private func button(_ line: Line, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: BorealTokens.Spacing.small) {
                Text(styled(line)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(BorealTextStyle.caption.font)
                    .foregroundStyle(BorealTokens.Colors.outline)
                    .accessibilityHidden(true)
            }
            .padding(.trailing, BorealTokens.Spacing.small)
            .frame(minHeight: ComponentMetrics.minimumHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: StyledLine.spoken([spokenDate, line.spoken])))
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
