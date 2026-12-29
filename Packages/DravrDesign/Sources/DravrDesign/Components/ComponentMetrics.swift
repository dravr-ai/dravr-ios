// ABOUTME: The dimensions the thread components share that the token file has no scale for: targets, avatars, hairlines.
// ABOUTME: Spacing and radii always come from BorealTokens; only sizes of whole elements are named here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// Sizes of whole elements, in points at the default text size.
///
/// The token file carries a spacing scale and a radius scale and no size scale, so the size of an
/// avatar or of a touch target is named once here. A view that should grow with the person's text
/// size reads one of these through `ScaledMetric`.
public enum ComponentMetrics {
    /// The smallest touch target, from Apple's Human Interface Guidelines.
    public static let minimumHitTarget: CGFloat = 44
    /// The corner radius that makes a control of the smallest target height a capsule, and keeps
    /// the same corner once the control grows to several lines.
    static let chromeRadius: CGFloat = minimumHitTarget / 2
    /// The width of a hairline: a card border, a divider between rows.
    static let hairline: CGFloat = 1
    /// The width of the dashed outline around a message that has not left the device.
    static let pendingOutline: CGFloat = 1.5
    /// The dash and the gap of that outline.
    static let pendingDash: [CGFloat] = [BorealTokens.Spacing.extraSmall, BorealTokens.Spacing.extraSmall]
    /// The diameter of a status dot.
    static let statusDot: CGFloat = BorealTokens.Spacing.small
    /// The avatar beside a message in the thread.
    static let threadAvatar: CGFloat = BorealTokens.Spacing.large
    /// The avatar in a room's title.
    static let titleAvatar: CGFloat = 40
    /// The avatar of a row in the room list.
    static let rowAvatar: CGFloat = BorealTokens.Spacing.extraExtraLarge
    /// The tile beside a row of a settings list (the canvas's data-source tile).
    static let listAvatar: CGFloat = BorealTokens.Spacing.extraLarge
    /// The share of an avatar's side the Dravr mark takes inside it.
    static let markShare: CGFloat = 0.66
    /// The most of the thread's width the reader's own message takes (the canvas's max-width 84 %).
    static let ownBubbleShare: CGFloat = 0.84
    /// The most of the thread's width someone else's message, avatar included, takes (max-width 80 %).
    static let otherBubbleShare: CGFloat = 0.8
    /// The room a message leaves free on the other speaker's side at the accessibility text sizes,
    /// where every point of width carries text and a share would waste it.
    static let bubbleGutterAccessibility: CGFloat = BorealTokens.Spacing.medium
    /// The smallest height of a row in the room list.
    static let roomRowHeight: CGFloat = 72
    /// The smallest side of an unread badge.
    static let badgeSide: CGFloat = 20
    /// The diameter of the dot of an unread row that is not told how many messages it holds.
    static let unreadDot: CGFloat = BorealTokens.Spacing.smPlus
    /// The side of a marker in the day's timeline (the canvas's 20 pt circle).
    static let timelineMarker: CGFloat = 20
    /// The stroke of the hollow ring that marks a timeline item still to come (the canvas's 2 pt border).
    static let upcomingRing: CGFloat = 2
    /// The height of the structure chart on the Today sheet at the default text size.
    static let structureChartHeight: CGFloat = 56
    /// The gap between two bars of the chart, and of the strip's glyph.
    static let structureChartGap: CGFloat = 3
    static let structureGlyphGap: CGFloat = 1
    /// The size of the strip's glyph.
    static let structureGlyphWidth: CGFloat = 46
    static let structureGlyphHeight: CGFloat = 22
    /// The share of the chart's height an ease bar takes, against the whole height of work.
    static let structureEaseShare: CGFloat = 0.36
    /// The side of the small ring that marks a timeline item the server says is neither done nor to come.
    static let notedRing: CGFloat = 12
    /// The stroke of that ring.
    static let notedRingWidth: CGFloat = 1.5
    /// The width of the weekday-and-number stamp at the head of a week row.
    static let dayStampWidth: CGFloat = 40
    /// The smallest height of a row in the week.
    static let weekRowHeight: CGFloat = 52
    /// The most lines a preview or the composer shows before it scrolls or truncates.
    static let composerLineLimit = 5
    /// The most lines the composer, and the placeholder over it, show at the accessibility sizes
    /// once the person writes, where each line is about four times the default height.
    static let composerLineLimitAccessible = 3
    /// The most lines a thread title's name or subtitle takes in the bar, at every text size.
    static let roomTitleLineLimit = 2
    /// The margin over and under the text of a title that is a button. A room title's own margin
    /// takes the capsule of a wrapped line up to the status bar at the largest text sizes.
    static let titleButtonTextMargin: CGFloat = BorealTokens.Spacing.extraSmall / 2
    /// The glyph that separates two short facts set on one line ("coach · 08:05").
    public static let inlineSeparator = " · "
    /// The space between a message and the time set after it in the same bubble.
    static let timeSeparator = "\u{2002}"
    /// The glyph VoiceOver pauses on between the parts of a combined element.
    static let spokenSeparator = ", "
}

/// What a status dot says: the colour is never the only carrier, the text beside it says it too.
public enum StatusTone: Sendable, Equatable, CaseIterable {
    /// Nothing to act on.
    case neutral
    /// Done, validated, in place.
    case success
    /// Waiting on something, or not in place yet.
    case warning
    /// Failed, or needs the person now.
    case error

    var color: Color {
        switch self {
        case .neutral: BorealTokens.Colors.outline
        case .success: BorealTokens.Colors.success
        case .warning: BorealTokens.Colors.warning
        case .error: BorealTokens.Colors.error
        }
    }
}

/// The fill of a card or of an incoming bubble: the lowest surface in the light appearance and a
/// raised one in the dark appearance, where a card must sit above the page and not below it.
///
/// ```swift
/// RoundedRectangle(cornerRadius: BorealTokens.Radius.extraExtraLarge).fill(.borealCard)
/// ```
public struct BorealCardFill: ShapeStyle {
    /// Creates the card fill.
    public init() {}

    /// The surface token of the appearance the view is drawn in.
    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark
            ? BorealTokens.Colors.surfaceContainerHigh : BorealTokens.Colors.surfaceContainerLowest
    }
}

extension ShapeStyle where Self == BorealCardFill {
    /// The fill of a card or of an incoming bubble.
    public static var borealCard: BorealCardFill { BorealCardFill() }
}

extension View {
    /// Draws this view as a Boreal content card: the card fill, a hairline border and the card radius.
    ///
    /// A card is content, so it is opaque and never glass.
    public func borealCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: BorealTokens.Radius.extraExtraLarge, style: .continuous)
        return
            background(.borealCard, in: shape)
            .overlay(shape.strokeBorder(BorealTokens.Colors.ghostBorder, lineWidth: ComponentMetrics.hairline))
            .clipShape(shape)
    }
}

/// A status dot: a filled circle in the tone's colour, hidden from VoiceOver.
struct StatusDot: View {
    @ScaledMetric(relativeTo: .footnote) private var side = ComponentMetrics.statusDot
    let tone: StatusTone

    var body: some View {
        Circle()
            .fill(tone.color)
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// Builds one line of text whose parts differ in face, weight or colour, so the line still wraps as one text.
enum StyledLine {
    /// One part of a line.
    struct Part {
        let text: String
        let color: Color
        let font: Font

        init(_ text: String, color: Color, font: Font) {
            self.text = text
            self.color = color
            self.font = font
        }

        init(_ text: String, color: Color, style: BorealTextStyle, weight: Font.Weight = BorealTokens.Weight.normal) {
            self.init(text, color: color, font: style.font.weight(weight))
        }
    }

    /// The parts set one after the other, empty parts left out.
    static func make(_ parts: [Part]) -> AttributedString {
        var line = AttributedString()
        for part in parts where !part.text.isEmpty {
            var run = AttributedString(part.text)
            run.font = part.font
            run.foregroundColor = part.color
            line.append(run)
        }
        return line
    }

    /// What VoiceOver reads for an element made of several texts: the non-empty parts, each followed by a pause.
    static func spoken(_ parts: [String?]) -> String {
        parts.compactMap { $0 }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ComponentMetrics.spokenSeparator)
    }
}
