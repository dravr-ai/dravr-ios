// ABOUTME: A person's message in the thread: the reader's own on the tint at the trailing edge, anyone else's on a card.
// ABOUTME: One VoiceOver element per message, at most a share of the thread wide; tail and avatar follow the direction.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A message a person wrote. The agent does not speak in a bubble: see `AgentMessage`.
///
/// ```swift
/// MessageBubble(entry.content, sender: .other(name: "Marc", role: coachLabel, initials: "M"), time: "19:02")
/// MessageBubble(draft.text, sender: .own(spokenName: youLabel), footnote: queuedLabel, delivery: .pending)
/// MessageBubble(draft.text, sender: .own(spokenName: youLabel), footnote: notSentLabel, delivery: .failed)
/// ```
public struct MessageBubble: View {
    /// Where the reader's own message stands on its way to the server.
    public enum Delivery: Sendable, Equatable {
        /// The server holds it.
        case sent
        /// It has not reached the server and will go on its own: the dashed outline and the clock.
        case pending
        /// It did not get through and will not be sent again by itself: the error mark, the
        /// Messages convention for a message that waits on the person.
        case failed
    }

    /// The symbol before a footnote and its ink, which says how the message stands.
    struct FootnoteMark: Equatable {
        let symbol: String
        let ink: Color
    }
    /// Who wrote the message.
    public enum Sender: Sendable, Equatable {
        /// The reader. `spokenName` is what VoiceOver says before the text, since nothing on screen names them.
        case own(spokenName: String? = nil)
        /// Someone else in the room: the name over the bubble, an optional role after it, and the avatar's initials.
        /// A `nil` name draws no name (the role alone, when there is one), and empty initials draw a person symbol.
        case other(name: String?, role: String? = nil, initials: String)
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let text: String
    private let sender: Sender
    private let time: String?
    private let footnote: String?
    private let isEmphasised: Bool
    private let delivery: Delivery
    private let showsSender: Bool

    /// Creates a bubble.
    ///
    /// - Parameters:
    ///   - text: The message, as the server stored it.
    ///   - sender: Who wrote it.
    ///   - time: The time of day, already formatted; it is set after the text in the 11 pt bubble time.
    ///   - footnote: A line under the bubble: where the message came from, why it has not left, or
    ///     what a correction is about.
    ///   - isEmphasised: Sets the text semibold, for an answer chosen from a fixed list.
    ///   - delivery: Where the reader's own message stands: a pending one has the dashed outline
    ///     and a clock before its footnote, a failed one the error mark.
    ///   - showsSender: Whether someone else's name and avatar are drawn. A message that continues
    ///     their run leaves both out and keeps the avatar's indent; VoiceOver still hears the name.
    public init(
        _ text: String, sender: Sender, time: String? = nil, footnote: String? = nil, isEmphasised: Bool = false,
        delivery: Delivery = .sent, showsSender: Bool = true
    ) {
        self.text = text
        self.sender = sender
        self.time = time
        self.footnote = footnote
        self.isEmphasised = isEmphasised
        self.delivery = delivery
        self.showsSender = showsSender
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        row
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text(verbatim: Self.spokenLabel(text: text, sender: sender, time: time, footnote: footnote)))
    }

    @ViewBuilder private var row: some View {
        switch sender {
        case .own:
            BubbleColumn(
                edge: .trailing, width: Self.columnWidth(isOwn: true, isAccessibilitySize: isAccessibilitySize)
            ) {
                VStack(alignment: .trailing, spacing: BorealTokens.Spacing.extraSmall) {
                    bubble
                    footnoteLine
                }
            }
        case .other(let name, let role, let initials):
            BubbleColumn(
                edge: .leading, width: Self.columnWidth(isOwn: false, isAccessibilitySize: isAccessibilitySize)
            ) {
                HStack(alignment: .bottom, spacing: BorealTokens.Spacing.small) {
                    // At the accessibility sizes the name line alone says who speaks, and the width goes to the text.
                    if !isAccessibilitySize {
                        BorealAvatar(initials.isEmpty ? .symbol(Self.unnamedSymbol) : .initials(initials))
                            .opacity(showsSender ? 1 : 0)
                    }
                    VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                        if showsSender, let line = Self.nameLine(name: name, role: role) {
                            Text(line)
                                .padding(.leading, BorealTokens.Spacing.extraSmall)
                        }
                        bubble
                        footnoteLine
                    }
                }
            }
        }
    }

    private var bubble: some View {
        Text(content)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, BorealTokens.Spacing.small)
            .padding(.horizontal, BorealTokens.Spacing.smMd)
            .background(fill, in: outline)
            .overlay {
                if isOwn {
                    if Self.isDashed(delivery) {
                        outline
                            .strokeBorder(
                                BorealTokens.Colors.primary,
                                style: StrokeStyle(
                                    lineWidth: ComponentMetrics.pendingOutline, dash: ComponentMetrics.pendingDash))
                    }
                } else {
                    outline.strokeBorder(BorealTokens.Colors.ghostBorder, lineWidth: ComponentMetrics.hairline)
                }
            }
    }

    @ViewBuilder private var footnoteLine: some View {
        if let footnote, !footnote.isEmpty {
            let mark = Self.footnoteMark(for: delivery)
            HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.xsPlus) {
                if let mark {
                    Image(systemName: mark.symbol).accessibilityHidden(true)
                }
                Text(verbatim: footnote)
            }
            .borealText(.caption)
            .foregroundStyle(mark?.ink ?? BorealTokens.Colors.outline)
            .padding(.horizontal, BorealTokens.Spacing.extraSmall)
        }
    }

    private var content: AttributedString {
        Self.content(text, time: time, isOwn: isOwn, isEmphasised: isEmphasised)
    }

    /// The message and, after it, its time: one text, so the time follows the last word and wraps
    /// with it. The time is SF with tabular digits, read on its own and not against other figures,
    /// which is what the mono face is for.
    static func content(_ text: String, time: String?, isOwn: Bool, isEmphasised: Bool) -> AttributedString {
        let words = Self.ink(isOwn: isOwn)
        var parts = [
            StyledLine.Part(
                text, color: words, style: .callout,
                weight: isEmphasised ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
        ]
        if let time, !time.isEmpty {
            parts.append(
                StyledLine.Part(
                    ComponentMetrics.timeSeparator + time,
                    color: isOwn ? words : BorealTokens.Colors.outline,
                    font: BorealTextStyle.bubbleTimestamp.font.monospacedDigit()))
        }
        return StyledLine.make(parts)
    }

    private var isOwn: Bool {
        if case .own = sender { true } else { false }
    }

    /// Whether the bubble has the dashed outline: only a message that will still go on its own.
    static func isDashed(_ delivery: Delivery) -> Bool {
        delivery == .pending
    }

    /// The mark before the footnote: the clock of a message on its way, the error mark of one
    /// that waits on the person, none for a message the server holds.
    static func footnoteMark(for delivery: Delivery) -> FootnoteMark? {
        switch delivery {
        case .sent: nil
        case .pending: FootnoteMark(symbol: "clock", ink: BorealTokens.Colors.onSurfaceVariant)
        case .failed: FootnoteMark(symbol: "exclamationmark.circle", ink: BorealTokens.Colors.error)
        }
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    /// The most width a message takes out of the thread's `width`: a share of it, as the canvas sets
    /// a max-width, except at the accessibility sizes, where it leaves only a narrow gutter.
    static func columnWidth(isOwn: Bool, isAccessibilitySize: Bool) -> @Sendable (CGFloat) -> CGFloat {
        if isAccessibilitySize {
            return { width in max(width - ComponentMetrics.bubbleGutterAccessibility, 0) }
        }
        let share = isOwn ? ComponentMetrics.ownBubbleShare : ComponentMetrics.otherBubbleShare
        return { width in width * share }
    }

    /// The ink of the message's words: on the tint for the reader's own, on the card for anyone else's.
    private static func ink(isOwn: Bool) -> Color {
        isOwn ? BorealTokens.Colors.onPrimaryContainer : BorealTokens.Colors.onSurface
    }

    private var fill: AnyShapeStyle {
        isOwn ? AnyShapeStyle(BorealTokens.Colors.primaryContainer) : AnyShapeStyle(.borealCard)
    }

    /// Three round corners and a small one on the speaker's side, at the bottom.
    ///
    /// The canvas rounds a bubble 18 pt; the token scale steps from 16 to 9999 with nothing between,
    /// so the bubble takes the largest finite radius the tokens carry rather than a number of its own.
    private var outline: UnevenRoundedRectangle {
        let round = BorealTokens.Radius.extraExtraLarge
        let tail = BorealTokens.Radius.medium
        return UnevenRoundedRectangle(
            topLeadingRadius: round, bottomLeadingRadius: isOwn ? round : tail,
            bottomTrailingRadius: isOwn ? tail : round, topTrailingRadius: round, style: .continuous)
    }

    /// The avatar of someone the room does not name.
    static let unnamedSymbol = "person.fill"

    /// The line over someone else's bubble: the name, then the role in a lighter ink. `nil` when
    /// there is neither, so no empty line is drawn.
    static func nameLine(name: String?, role: String?) -> AttributedString? {
        var parts: [StyledLine.Part] = []
        if let name, !name.isEmpty {
            parts.append(
                StyledLine.Part(
                    name, color: BorealTokens.Colors.onSurfaceVariant, style: .caption,
                    weight: BorealTokens.Weight.semibold))
        }
        if let role, !role.isEmpty {
            let separator = parts.isEmpty ? "" : ComponentMetrics.inlineSeparator
            parts.append(StyledLine.Part(separator + role, color: BorealTokens.Colors.outline, style: .caption))
        }
        return parts.isEmpty ? nil : StyledLine.make(parts)
    }

    /// What VoiceOver reads: who, in what role, the words, when, and the line under the bubble.
    static func spokenLabel(text: String, sender: Sender, time: String?, footnote: String?) -> String {
        switch sender {
        case .own(let spokenName):
            StyledLine.spoken([spokenName, text, time, footnote])
        case .other(let name, let role, _):
            StyledLine.spoken([name, role, text, time, footnote])
        }
    }
}

/// Lays one message out at the edge of its speaker, no wider than `width` gives it of the thread.
///
/// A layout and not a spacer, because the canvas limits a message to a share of the thread's width
/// and only a layout reads the width it is offered. SwiftUI mirrors a layout's placement in a
/// right-to-left direction, so the trailing edge stays the reader's side.
struct BubbleColumn: Layout {
    /// The side of the thread the message keeps to.
    let edge: HorizontalEdge
    /// The most width the message takes out of the width the thread offers.
    let width: @Sendable (CGFloat) -> CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let message = subviews.first else { return .zero }
        // An unbounded offer (a horizontal scroll) has no share to take, so the message keeps its own width.
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let size = message.sizeThatFits(ProposedViewSize(width: offered.map(width), height: proposal.height))
        return CGSize(width: offered ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let message = subviews.first else { return }
        let size = message.sizeThatFits(ProposedViewSize(width: width(bounds.width), height: bounds.height))
        let leadingX = edge == .leading ? bounds.minX : bounds.maxX - size.width
        message.place(at: CGPoint(x: leadingX, y: bounds.minY), proposal: ProposedViewSize(size))
    }
}

#if DEBUG
    #Preview("Bubbles") {
        ComponentSamples.bubbles.padding().background(BorealTokens.Colors.surface)
    }
#endif
