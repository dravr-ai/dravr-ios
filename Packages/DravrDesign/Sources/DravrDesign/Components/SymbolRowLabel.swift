// ABOUTME: A list row's label: a symbol, a title with an optional line under it, and a value at the trailing edge.
// ABOUTME: A value too long to sit beside the title goes under it, in the title's column, never under the symbol.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The label of a row that pushes a screen, such as a settings row.
///
/// At the accessibility text sizes the symbol sits above the title, so the title keeps the row's
/// width. A value that does not fit beside the title moves under it and stays in the title's
/// column, so it lines up with the title and the list's separator instead of with the symbol.
///
/// ```swift
/// NavigationLink(value: route) {
///     SymbolRowLabel(checkInTitle, symbol: "sun.max", value: dailyLabel)
/// }
/// ```
public struct SymbolRowLabel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The symbol column, one width for every row so the titles line up.
    @ScaledMetric(relativeTo: .body) private var symbolWidth = BorealTokens.Spacing.large
    private let title: String
    private let symbol: String
    private let value: String?
    private let detail: String?

    /// Creates a row label.
    ///
    /// - Parameters:
    ///   - title: What the row opens.
    ///   - symbol: The SF Symbol before the title, drawn in the primary colour.
    ///   - value: The row's current setting, at the trailing edge or under the title.
    ///   - detail: A line under the title, such as what the screen asks of the person.
    public init(_ title: String, symbol: String, value: String? = nil, detail: String? = nil) {
        self.title = title
        self.symbol = symbol
        self.value = value.flatMap { $0.isEmpty ? nil : $0 }
        self.detail = detail.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        label
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var label: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                icon
                text
            }
        } else {
            HStack(spacing: BorealTokens.Spacing.smMd) {
                icon
                    .frame(width: symbolWidth)
                text
            }
        }
    }

    /// The titles and the value, in one column after the symbol.
    private var text: some View {
        TrailingOrBelow(spacing: BorealTokens.Spacing.small, lineSpacing: BorealTokens.Spacing.extraSmall) {
            titles
            if let value {
                Text(verbatim: value)
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
        #if !os(watchOS)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        #endif
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(verbatim: title)
                .borealText(.body)
                .foregroundStyle(BorealTokens.Colors.onSurface)
            if let detail {
                Text(verbatim: detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    private var icon: some View {
        Image(systemName: symbol)
            .foregroundStyle(BorealTokens.Colors.primary)
            .accessibilityHidden(true)
    }
}

/// Two views: the second at the trailing edge when both fit on one line at their natural widths,
/// otherwise under the first and at its leading edge, so a long value never squeezes the title.
struct TrailingOrBelow: Layout {
    /// Where the two views go in a width, and the size they take together.
    struct Placement: Equatable {
        let first: CGRect
        let second: CGRect
        let size: CGSize
    }

    let spacing: CGFloat
    let lineSpacing: CGFloat

    /// The placement of a first view and a second one in a width.
    ///
    /// - Parameters:
    ///   - width: The width offered, or `nil` for an unbounded offer.
    ///   - firstIdeal: The first view's natural size.
    ///   - secondIdeal: The second view's natural size.
    ///   - firstIn: The first view's size when offered a width.
    ///   - secondIn: The second view's size when offered a width.
    /// - Returns: Each view's frame, from the layout's origin, and the size they take together.
    func placement(
        in width: CGFloat?, firstIdeal: CGSize, secondIdeal: CGSize, firstIn: (CGFloat?) -> CGSize,
        secondIn: (CGFloat?) -> CGSize
    ) -> Placement {
        let besideWidth = firstIdeal.width + spacing + secondIdeal.width
        if besideWidth <= (width ?? .infinity) {
            let total = width ?? besideWidth
            let height = max(firstIdeal.height, secondIdeal.height)
            return Placement(
                first: CGRect(
                    origin: CGPoint(x: 0, y: (height - firstIdeal.height) / 2), size: firstIdeal),
                second: CGRect(
                    origin: CGPoint(x: total - secondIdeal.width, y: (height - secondIdeal.height) / 2),
                    size: secondIdeal),
                size: CGSize(width: total, height: height))
        }
        let top = firstIn(width)
        let bottom = secondIn(width)
        let gap = bottom.height > 0 ? lineSpacing : 0
        return Placement(
            first: CGRect(origin: .zero, size: top),
            second: CGRect(origin: CGPoint(x: 0, y: top.height + gap), size: bottom),
            size: CGSize(width: width ?? max(top.width, bottom.width), height: top.height + gap + bottom.height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        guard let first = subviews.first else {
            return .zero
        }
        guard subviews.count > 1 else {
            return first.sizeThatFits(proposal)
        }
        return placement(proposal.width, first: first, second: subviews[1]).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard let first = subviews.first else {
            return
        }
        guard subviews.count > 1 else {
            first.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            return
        }
        let plan = placement(bounds.width, first: first, second: subviews[1])
        for (subview, frame) in [(first, plan.first), (subviews[1], plan.second)] {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func placement(_ width: CGFloat?, first: LayoutSubview, second: LayoutSubview) -> Placement {
        placement(
            in: width, firstIdeal: first.sizeThatFits(.unspecified), secondIdeal: second.sizeThatFits(.unspecified),
            firstIn: { first.sizeThatFits(ProposedViewSize(width: $0, height: nil)) },
            secondIn: { second.sizeThatFits(ProposedViewSize(width: $0, height: nil)) })
    }
}

#if DEBUG
    #Preview("Row labels") {
        List {
            SymbolRowLabel("Data sources", symbol: "arrow.triangle.2.circlepath", detail: "Connect a provider")
            SymbolRowLabel("Check-in", symbol: "sun.max", value: "Every day")
            SymbolRowLabel("Morning brief", symbol: "sunrise", value: "Paused until your coach turns it back on")
        }
    }
#endif
