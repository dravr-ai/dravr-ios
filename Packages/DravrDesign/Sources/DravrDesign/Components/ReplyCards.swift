// ABOUTME: The cards that hang under an agent's reply: choices to tap, a connection to make again, flagged claims,
// ABOUTME: a pre-formatted list and a chart image. Content, so flat Boreal surfaces; each is one VoiceOver unit or a control.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// Controls a reply offers: an optional title over pill buttons that wrap onto as many lines as they
/// need, and stack one per line at the accessibility sizes.
///
/// ```swift
/// ReplyChoices(title: actions.title, choices: [.init(label: "More", opensLink: false) { send("more") }])
/// ```
public struct ReplyChoices: View {
    /// One control.
    public struct Choice: Identifiable {
        /// The control's position in its group, which identifies it.
        public let id: Int
        let label: String
        let opensLink: Bool
        let action: () -> Void

        /// Creates a control.
        ///
        /// - Parameters:
        ///   - id: Its position in the group.
        ///   - label: The button's text, as the server wrote it.
        ///   - opensLink: Marks a control that leaves the app for a web page.
        ///   - action: What a tap does.
        public init(id: Int, label: String, opensLink: Bool, action: @escaping () -> Void) {
            self.id = id
            self.label = label
            self.opensLink = opensLink
            self.action = action
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let title: String?
    private let choices: [Choice]

    /// Creates the group of `choices` under `title`.
    public init(title: String?, choices: [Choice]) {
        self.title = title
        self.choices = choices
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            if let title, !title.isEmpty {
                Text(verbatim: title)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
                    .accessibilityAddTraits(.isHeader)
            }
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) { buttons }
            } else {
                WrappingRow(spacing: BorealTokens.Spacing.small) { buttons }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        ForEach(choices) { choice in
            Button(action: choice.action) {
                if choice.opensLink {
                    Label {
                        Text(verbatim: choice.label)
                    } icon: {
                        Image(systemName: "arrow.up.right")
                    }
                    .labelStyle(.titleAndIcon)
                } else {
                    Text(verbatim: choice.label)
                }
            }
            .buttonStyle(BorealPillButtonStyle(.tonal))
            .accessibilityAddTraits(choice.opensLink ? .isLink : [])
        }
    }
}

/// A provider connection the reply asks the person to make again: why, in the platform's words,
/// the one call to action, then what to do after it.
///
/// ```swift
/// ReconnectCard(before: words.before, actionLabel: reconnectLabel, after: words.after) { openURL(url) }
/// ```
public struct ReconnectCard: View {
    private let before: String
    private let actionLabel: String
    private let after: String
    private let action: () -> Void

    /// Creates the card.
    ///
    /// - Parameters:
    ///   - before: Why the connection must be made again, as the platform wrote it; empty when the
    ///     reply's prose says it.
    ///   - actionLabel: The button's text.
    ///   - after: What the platform says about once it is made; may be empty.
    ///   - action: What a tap does: opens the sign-in page.
    public init(before: String, actionLabel: String, after: String, action: @escaping () -> Void) {
        self.before = before
        self.actionLabel = actionLabel
        self.after = after
        self.action = action
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.xsPlus) {
            if !before.isEmpty {
                Text(verbatim: before)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
            }
            Button(actionLabel, action: action)
                .buttonStyle(BorealPillButtonStyle(.filled))
                .accessibilityAddTraits(.isLink)
            if !after.isEmpty {
                Text(verbatim: after)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The claims the platform flagged in a reply, each as a chip that says the claim and what is wrong
/// with it.
///
/// ```swift
/// ClaimChips([.init(claim: "20 km on Sunday", status: contradictedLabel, isContradicted: true)])
/// ```
public struct ClaimChips: View {
    /// One flagged claim.
    public struct Claim: Equatable, Sendable {
        let claim: String
        let status: String
        let isContradicted: Bool

        /// Creates a claim.
        ///
        /// - Parameters:
        ///   - claim: The claim's own sentence.
        ///   - status: What is wrong with it, worded for the reader.
        ///   - isContradicted: Whether it broke a bound, which is stronger than lacking evidence.
        public init(claim: String, status: String, isContradicted: Bool) {
            self.claim = claim
            self.status = status
            self.isContradicted = isContradicted
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let claims: [Claim]

    /// Creates the chips of `claims`.
    public init(_ claims: [Claim]) {
        self.claims = claims
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.xsPlus) { chips }
        } else {
            WrappingRow(spacing: BorealTokens.Spacing.xsPlus) { chips }
        }
    }

    private var chips: some View {
        ForEach(Array(claims.enumerated()), id: \.offset) { item in
            let claim = item.element
            HStack(spacing: BorealTokens.Spacing.xsPlus) {
                StatusDot(tone: claim.isContradicted ? .error : .warning)
                Text(StyledLine.make(Self.parts(of: claim)))
            }
            .padding(.vertical, BorealTokens.Spacing.extraSmall)
            .padding(.horizontal, BorealTokens.Spacing.smPlus)
            .background(BorealTokens.Colors.surfaceContainerLow, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: StyledLine.spoken([claim.claim, claim.status])))
        }
    }

    private static func parts(of claim: Claim) -> [StyledLine.Part] {
        [
            StyledLine.Part(claim.claim, color: BorealTokens.Colors.onSurfaceVariant, style: .caption),
            StyledLine.Part(
                ComponentMetrics.inlineSeparator + claim.status, color: BorealTokens.Colors.outline, style: .caption),
        ]
    }
}

/// Text the server laid out itself, such as a list of activities, on a card.
///
/// ```swift
/// PreformattedCard(list.text)
/// ```
public struct PreformattedCard: View {
    private let text: String

    /// Creates the card showing `text` as the server wrote it.
    public init(_ text: String) {
        self.text = text
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Text(verbatim: text)
            .borealText(.footnote)
            .foregroundStyle(BorealTokens.Colors.onSurface)
            .padding(.vertical, BorealTokens.Spacing.smPlus)
            .padding(.horizontal, BorealTokens.Spacing.mdMinus)
            .frame(maxWidth: .infinity, alignment: .leading)
            .borealCard()
    }
}

/// A chart the server rendered as an image, on a card, with its caption under it.
///
/// ```swift
/// ChartImageCard(url: imageURL, caption: caption, spokenLabel: chartLabel)
/// ```
public struct ChartImageCard: View {
    private let url: URL
    private let caption: String?
    private let spokenLabel: String

    /// Creates the card.
    ///
    /// - Parameters:
    ///   - url: The signed, short-lived address of the image.
    ///   - caption: What the chart shows, under it.
    ///   - spokenLabel: What VoiceOver calls the chart.
    public init(url: URL, caption: String?, spokenLabel: String) {
        self.url = url
        self.caption = caption
        self.spokenLabel = spokenLabel
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFit()
                } else if phase.error != nil {
                    Image(systemName: "chart.xyaxis.line")
                        .font(BorealTextStyle.title2.font)
                        .foregroundStyle(BorealTokens.Colors.outline)
                        .frame(maxWidth: .infinity, minHeight: ComponentMetrics.minimumHitTarget)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: ComponentMetrics.minimumHitTarget)
                }
            }
            .accessibilityLabel(Text(verbatim: spokenLabel))
            .accessibilityAddTraits(.isImage)
            if let caption, !caption.isEmpty {
                Text(verbatim: caption)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
                    .accessibilityHidden(true)
            }
        }
        .padding(BorealTokens.Spacing.smPlus)
        .borealCard()
    }
}

/// Lays its children out left to right and wraps them onto the next line when the width runs out,
/// as chips and short buttons do. SwiftUI mirrors the placement in a right-to-left direction.
public struct WrappingRow: Layout {
    let spacing: CGFloat

    /// Creates a row that leaves `spacing` between its children and between its lines.
    public init(spacing: CGFloat) {
        self.spacing = spacing
    }

    /// The row's size: every line of its children at the width offered, one above the other.
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? .infinity
        let rows = Self.rows(of: subviews, within: width, spacing: spacing)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: width.isFinite ? width : widest, height: height)
    }

    /// Places the children left to right, onto the next line where one would pass the width.
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var top = bounds.minY
        for row in Self.rows(of: subviews, within: bounds.width, spacing: spacing) {
            var leading = bounds.minX
            for index in row.indices {
                let size = Self.size(of: subviews[index], within: bounds.width)
                subviews[index].place(at: CGPoint(x: leading, y: top), proposal: ProposedViewSize(size))
                leading += size.width + spacing
            }
            top += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    /// A child's size, never wider than the row: a long label wraps inside its own frame.
    private static func size(of subview: LayoutSubview, within width: CGFloat) -> CGSize {
        let ideal = subview.sizeThatFits(.unspecified)
        guard ideal.width > width, width.isFinite else {
            return ideal
        }
        return subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    private static func rows(of subviews: Subviews, within width: CGFloat, spacing: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = size(of: subviews[index], within: width)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, needed > width {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty {
            rows.append(current)
        }
        return rows
    }
}

#if DEBUG
    #Preview("Reply cards") {
        ComponentSamples.replyCards.padding().background(BorealTokens.Colors.surface)
    }
#endif
