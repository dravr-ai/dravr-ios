// ABOUTME: The labelled control of pages a swipe apart, « Athlètes · Moi »: a label per page, and a pill that follows the swipe.
// ABOUTME: For the bar's centre, on the system's glass; a page where something waits carries a red mark, said in words too.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if !os(watchOS)
    public import SwiftUI

    /// Names the pages of a paged view in the navigation bar, shows which one is on screen, and goes
    /// to another on a tap.
    ///
    /// The pill is drawn from `position`, how far the pages have moved, and not from the page chosen:
    /// it stretches from one label to the next as the finger moves them, and shrinks onto the label
    /// it reaches. A principal toolbar item gets no glass from the bar, so the control asks for it, as
    /// ``RoomTitle`` does. VoiceOver reads a tab bar, each label a button with its selected state.
    ///
    /// ```swift
    /// .toolbar {
    ///     ToolbarItem(placement: .principal) {
    ///         PagesControl(
    ///             [.init(.athletes, title: athletes, mark: waitingSentence), .init(.own, title: me)],
    ///             selection: page, position: position
    ///         ) { page = $0 }
    ///     }
    /// }
    /// ```
    public struct PagesControl<Page: Hashable & Sendable>: View {
        /// One page: its label, and what its red mark says while something waits there.
        public struct Item: Identifiable, Equatable, Sendable {
            /// The page.
            public let page: Page
            let title: String
            let mark: String?

            /// The page.
            public var id: Page { page }

            /// Creates a page's label. `mark` is what the red mark beside it says to VoiceOver;
            /// `nil` draws none.
            public init(_ page: Page, title: String, mark: String? = nil) {
                self.page = page
                self.title = title
                self.mark = mark
            }
        }

        private let items: [Item]
        private let selection: Page
        private let position: CGFloat
        private let select: (Page) -> Void
        /// Where each label was laid out, which the pill is drawn from.
        @State private var labels: [Page: CGRect] = [:]

        /// Creates the control.
        ///
        /// - Parameters:
        ///   - items: The pages in their order on screen.
        ///   - selection: The page on screen, or the one a swipe is settling on.
        ///   - position: How far the pages have moved, in pages: 0 on the first, 1 on the second.
        ///   - select: Goes to a page.
        public init(_ items: [Item], selection: Page, position: CGFloat, select: @escaping (Page) -> Void) {
            self.items = items
            self.selection = selection
            self.position = position
            self.select = select
        }

        /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
        public var body: some View {
            HStack(spacing: 0) {
                ForEach(items) { item in
                    label(item)
                }
            }
            .background(alignment: .topLeading) { pill }
            .coordinateSpace(.named(Self.space))
            .glassEffect(.regular, in: Capsule())
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isTabBar)
        }

        private func label(_ item: Item) -> some View {
            let isSelected = item.page == selection
            return Button {
                select(item.page)
            } label: {
                HStack(spacing: BorealTokens.Spacing.xsPlus) {
                    Text(verbatim: item.title)
                        .borealText(.subheadline)
                        .fontWeight(BorealTokens.Weight.semibold)
                        .foregroundStyle(
                            isSelected ? BorealTokens.Colors.onSurface : BorealTokens.Colors.onSurfaceVariant
                        )
                        .lineLimit(1)
                    if item.mark != nil {
                        StatusDot(tone: .error)
                    }
                }
                .padding(.horizontal, BorealTokens.Spacing.medium)
                .frame(minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(Self.space))
            } action: { frame in
                labels[item.page] = frame
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: item.title))
            .accessibilityValue(Text(verbatim: item.mark ?? ""))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityShowsLargeContentViewer {
                Text(verbatim: item.title)
            }
        }

        @ViewBuilder private var pill: some View {
            if let span = PagePill.span(over: items.compactMap { labels[$0.page] }, at: position) {
                Capsule()
                    .fill(BorealTokens.Colors.surfaceContainerHighest)
                    .frame(
                        width: max(span.width - 2 * Self.pillInset, 0), height: max(span.height - 2 * Self.pillInset, 0)
                    )
                    .offset(x: span.minX + Self.pillInset, y: span.minY + Self.pillInset)
                    .accessibilityHidden(true)
            }
        }

        /// The glass left around the pill.
        private static var pillInset: CGFloat { BorealTokens.Spacing.extraSmall }
        nonisolated private static var space: String { "PagesControl" }
    }

    /// Where the pill of a ``PagesControl`` lies.
    enum PagePill {
        /// The stretch of `labels` the pill covers at `position`, in pages. Between two labels its far
        /// edge leads over the first half of the way and its near edge follows over the second, so
        /// halfway it covers both. A position past either end stays on the last label there.
        static func span(over labels: [CGRect], at position: CGFloat) -> CGRect? {
            guard let last = labels.indices.last else {
                return nil
            }
            let place = min(max(position, 0), CGFloat(last))
            let index = min(Int(place), last)
            let near = labels[index]
            guard index < last else {
                return near
            }
            let next = labels[index + 1]
            let share = place - CGFloat(index)
            let leading = blend(near.minX, next.minX, max(2 * share - 1, 0))
            let trailing = blend(near.maxX, next.maxX, min(2 * share, 1))
            return CGRect(x: leading, y: near.minY, width: trailing - leading, height: near.height)
        }

        private static func blend(_ start: CGFloat, _ end: CGFloat, _ share: CGFloat) -> CGFloat {
            start + (end - start) * share
        }
    }

    #if DEBUG
        #Preview("Pages control") {
            ComponentSamples.pagesControl.padding().background(BorealTokens.Colors.surface)
        }
    #endif
#endif
