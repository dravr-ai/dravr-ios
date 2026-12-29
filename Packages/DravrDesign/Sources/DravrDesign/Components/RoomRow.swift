// ABOUTME: A room as the list shows it and as a thread's title shows it: avatar, name, last words, time and unread count.
// ABOUTME: One VoiceOver element per row; an unread row says so in words, and in the tint of its time and its badge.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// One room in the list of threads.
///
/// ```swift
/// RoomRow(
///     name: room.title, avatar: .symbol("person.2"), shape: .roundedSquare, preview: room.lastMessage?.preview,
///     time: room.lastMessageTime, unreadCount: room.unreadCount, unreadLabel: unreadSentence)
/// ```
public struct RoomRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var badgeSide = ComponentMetrics.badgeSide
    @ScaledMetric(relativeTo: .caption) private var dotSide = ComponentMetrics.unreadDot
    private let name: String
    private let avatar: BorealAvatar.Content
    private let shape: BorealAvatar.Shape
    private let preview: String?
    private let showsWholePreview: Bool
    private let time: String?
    private let unreadCount: Int
    private let hasUnread: Bool
    private let unreadLabel: String?

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - name: The room's name.
    ///   - avatar: What the avatar shows.
    ///   - shape: A circle for one counterpart, a rounded square for several people.
    ///   - preview: The last message, prefixed with its author where the name does not already say
    ///     who wrote it, or a line about the room.
    ///   - showsWholePreview: Whether `preview` wraps to as many lines as it needs, for a line that
    ///     says why the row opens nothing. A message is cut short: opening its room shows the rest.
    ///   - time: When that message was written, already formatted.
    ///   - unreadCount: How many messages the reader has not seen. Zero hides the badge.
    ///   - hasUnread: Whether the reader has not seen some, for a row that is not told how many: a dot
    ///     takes the badge's place.
    ///   - unreadLabel: What the badge or the dot says, for VoiceOver.
    public init(
        name: String, avatar: BorealAvatar.Content, shape: BorealAvatar.Shape = .circle, preview: String? = nil,
        showsWholePreview: Bool = false, time: String? = nil, unreadCount: Int = 0, hasUnread: Bool = false,
        unreadLabel: String? = nil
    ) {
        self.name = name
        self.avatar = avatar
        self.shape = shape
        self.preview = preview
        self.showsWholePreview = showsWholePreview
        self.time = time
        self.unreadCount = unreadCount
        self.hasUnread = hasUnread
        self.unreadLabel = unreadLabel
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // The avatar is dropped and the facts stack, so the name and the last words keep the width.
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    nameText
                    previewText(lineLimit: 2)
                    HStack(spacing: BorealTokens.Spacing.small) {
                        timeText
                        badge
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: BorealTokens.Spacing.smMd) {
                    BorealAvatar(avatar, shape: shape, size: .row)
                    VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                        HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.small) {
                            nameText.frame(maxWidth: .infinity, alignment: .leading)
                            timeText
                        }
                        HStack(spacing: BorealTokens.Spacing.small) {
                            previewText(lineLimit: 1).frame(maxWidth: .infinity, alignment: .leading)
                            badge
                        }
                    }
                }
            }
        }
        // At the regular sizes the row is the canvas's fixed height and the list adds no inset; the
        // stacked accessibility layout and a whole preview grow past it and keep a margin between rows.
        .padding(
            .vertical, dynamicTypeSize.isAccessibilitySize || showsWholePreview ? BorealTokens.Spacing.small : 0
        )
        .frame(minHeight: ComponentMetrics.roomRowHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text(
                verbatim: Self.spokenLabel(
                    name: name, unreadLabel: isUnread ? unreadLabel : nil, preview: preview, time: time)))
    }

    private var isUnread: Bool { unreadCount > 0 || hasUnread }

    private var nameText: some View {
        Text(verbatim: name)
            .borealText(.callout)
            .fontWeight(BorealTokens.Weight.semibold)
            .foregroundStyle(BorealTokens.Colors.onSurface)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
    }

    @ViewBuilder private func previewText(lineLimit: Int) -> some View {
        if let preview, !preview.isEmpty {
            Text(verbatim: preview)
                .borealText(.subheadline)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .lineLimit(showsWholePreview ? nil : lineLimit)
                .fixedSize(horizontal: false, vertical: showsWholePreview)
        }
    }

    /// When the last message was written: SF with tabular digits, like the time in the thread. A
    /// time or a date is read on its own here, not set against a column of figures, which is what
    /// the mono face is for.
    @ViewBuilder private var timeText: some View {
        if let time, !time.isEmpty {
            Text(verbatim: time)
                .borealText(.caption)
                .fontWeight(isUnread ? BorealTokens.Weight.medium : BorealTokens.Weight.normal)
                .monospacedDigit()
                .foregroundStyle(isUnread ? BorealTokens.Colors.primary : BorealTokens.Colors.outline)
        }
    }

    /// How many messages wait: a count read on its own, in SF like the time over it.
    @ViewBuilder private var badge: some View {
        if unreadCount > 0 {
            Text(verbatim: unreadCount.formatted())
                .borealText(.caption)
                .monospacedDigit()
                .foregroundStyle(BorealTokens.Colors.onPrimary)
                .padding(.horizontal, BorealTokens.Spacing.xsPlus)
                .frame(minWidth: badgeSide, minHeight: badgeSide)
                .background(BorealTokens.Colors.primary, in: Capsule())
        } else if hasUnread {
            Circle()
                .fill(BorealTokens.Colors.primary)
                .frame(width: dotSide, height: dotSide)
        }
    }

    /// What VoiceOver reads: the room, that it has unread messages, the last words and when.
    static func spokenLabel(name: String, unreadLabel: String?, preview: String?, time: String?) -> String {
        StyledLine.spoken([name, unreadLabel, preview, time])
    }
}

/// A room's avatar, name and one line about it, for the title of its thread.
///
/// It sits in the bar as the canvas's header capsule: the avatar, then the name over one line, on
/// the system's glass. A principal toolbar item gets no glass from the bar itself, so the title
/// asks for it with `glassEffect`, which falls back by itself under Reduce Transparency and
/// Increase Contrast. The capsule takes the width the bar leaves it, as the canvas's flexible
/// header does, and the name and the subtitle each wrap onto a second line before truncating, at
/// every text size. The bar caps how far its principal item scales, so a long press shows both
/// lines whole in the large content viewer whenever the system offers it.
///
/// ```swift
/// .toolbar { ToolbarItem(placement: .principal) { RoomTitle(name: room.title, subtitle: members, avatar: .mark) } }
/// ```
public struct RoomTitle: View {
    private let name: String
    private let subtitle: String?
    private let avatar: BorealAvatar.Content
    private let shape: BorealAvatar.Shape
    /// The margin over and under the text alone. It shows only where wrapped lines outgrow the avatar.
    private let textMargin: CGFloat

    /// Creates a room title.
    public init(
        name: String, subtitle: String? = nil, avatar: BorealAvatar.Content, shape: BorealAvatar.Shape = .circle
    ) {
        self.init(
            name: name, subtitle: subtitle, avatar: avatar, shape: shape, textMargin: BorealTokens.Spacing.xsPlus)
    }

    /// Creates a room title with its own margin over and under the text.
    init(
        name: String, subtitle: String?, avatar: BorealAvatar.Content, shape: BorealAvatar.Shape = .circle,
        textMargin: CGFloat
    ) {
        self.name = name
        self.subtitle = subtitle
        self.avatar = avatar
        self.shape = shape
        self.textMargin = textMargin
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        HStack(spacing: BorealTokens.Spacing.smPlus) {
            BorealAvatar(avatar, shape: shape, size: .title)
                .padding(.vertical, BorealTokens.Spacing.xsPlus)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name)
                    .borealText(.callout)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .lineLimit(Self.lineLimit)
            .padding(.vertical, textMargin)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, BorealTokens.Spacing.xsPlus)
        .padding(.trailing, BorealTokens.Spacing.mdMinus)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityShowsLargeContentViewer {
            Text(verbatim: Self.largeContentLabel(name: name, subtitle: subtitle))
        }
    }

    /// What the large content viewer shows: the name, then the line about the room.
    static func largeContentLabel(name: String, subtitle: String?) -> String {
        StyledLine.spoken([name, subtitle])
    }

    /// The most lines the name and the subtitle each take: two at every text size, since the bar
    /// leaves the title a narrow slot and a group's member list rarely fits one line of it.
    static let lineLimit = ComponentMetrics.roomTitleLineLimit
}

/// The header over a group of rows: a short title, and optionally a figure after it.
///
/// ```swift
/// SectionHeader(weekLabel, trailing: sessionCount)
/// ```
public struct SectionHeader: View {
    private let title: String
    private let trailing: String?

    /// Creates a header. `trailing` is a figure set after the title in the number face.
    public init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.xsPlus) {
            Text(verbatim: title)
                .borealText(.footnote)
                .fontWeight(BorealTokens.Weight.semibold)
                .fixedSize(horizontal: false, vertical: true)
            if let trailing, !trailing.isEmpty {
                Text(verbatim: trailing)
                    .borealNumber(.footnote, weight: .medium)
            }
        }
        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, BorealTokens.Spacing.extraSmall)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#if DEBUG
    #Preview("Rooms") {
        ComponentSamples.rooms.padding().background(BorealTokens.Colors.surface)
    }
#endif
