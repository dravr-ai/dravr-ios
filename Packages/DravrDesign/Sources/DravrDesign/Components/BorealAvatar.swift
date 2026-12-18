// ABOUTME: The avatar of a speaker, a room or a data source: initials, a mark or an SF Symbol, on a circle or a rounded square.
// ABOUTME: The shape says what the room is: a circle is one counterpart, a rounded square is several people.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// An avatar. It is decoration beside a name that is always written out, so VoiceOver skips it.
///
/// ```swift
/// BorealAvatar(.initials("M"))                               // a person, beside a bubble
/// BorealAvatar(.mark)                                        // the agent
/// BorealAvatar(.symbol("person.2"), shape: .roundedSquare, size: .row)   // a group room, in the list
/// BorealAvatar(.initials("G"), shape: .roundedSquare, size: .list)       // a data source, in settings
/// BorealAvatar(.image(.providerStrava), shape: .roundedSquare, size: .list)   // a provider's own mark
/// ```
public struct BorealAvatar: View {
    /// What the avatar shows.
    public enum Content: Sendable, Equatable {
        /// A person's or a group's initials, as the caller derived them from the name.
        case initials(String)
        /// The Dravr mark: the agent.
        case mark
        /// An SF Symbol, by its system name.
        case symbol(String)
        /// A single-colour mark from an asset catalog, such as a data provider's logo, drawn in the
        /// text colour: a provider's brand rules allow its mark in black or white, never a tint.
        case image(ImageResource)
    }

    /// The outline of the avatar.
    public enum Shape: Sendable, Equatable {
        /// One counterpart: a person, or the agent.
        case circle
        /// Several people: a group room.
        case roundedSquare
    }

    /// Where the avatar sits, which decides its size.
    public enum Size: Sendable, Equatable, CaseIterable {
        /// Beside a message in the thread.
        case thread
        /// In a room's title.
        case title
        /// In a row of the room list.
        case row
        /// Beside a row of a settings list: a data source, a person in a group.
        case list

        var side: CGFloat {
            switch self {
            case .thread: ComponentMetrics.threadAvatar
            case .title: ComponentMetrics.titleAvatar
            case .row: ComponentMetrics.rowAvatar
            case .list: ComponentMetrics.listAvatar
            }
        }

        var textStyle: BorealTextStyle {
            switch self {
            case .thread: .caption
            case .list: .footnote
            case .title, .row: .subheadline
            }
        }

        /// The corner of the rounded square: the canvas's source tile keeps a tighter corner than
        /// a room's square, in step with its smaller side.
        var squareRadius: CGFloat {
            self == .list ? BorealTokens.Radius.large : BorealTokens.Radius.extraLarge
        }
    }

    @ScaledMetric private var side: CGFloat
    private let content: Content
    private let shape: Shape
    private let size: Size

    /// Creates an avatar.
    public init(_ content: Content, shape: Shape = .circle, size: Size = .thread) {
        self.content = content
        self.shape = shape
        self.size = size
        _side = ScaledMetric(wrappedValue: size.side, relativeTo: size.textStyle.textStyle)
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        glyph
            .frame(width: side, height: side)
            .background(fill, in: outline)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        switch content {
        case .initials(let initials):
            Text(verbatim: initials)
                .borealText(size.textStyle)
                .fontWeight(BorealTokens.Weight.semibold)
                .lineLimit(1)
                .foregroundStyle(ink)
        case .mark:
            let markSide = side * ComponentMetrics.markShare
            DravrMark()
                .stroke(ink, style: DravrMark.strokeStyle(side: markSide))
                .frame(width: markSide, height: markSide)
                // A right-to-left layout mirrors drawn shapes; the brand mark keeps its one orientation.
                .environment(\.layoutDirection, .leftToRight)
        case .symbol(let name):
            Image(systemName: name)
                .font(size.textStyle.font)
                .foregroundStyle(ink)
                .accessibilityHidden(true)
        case .image(let resource):
            let markSide = side * ComponentMetrics.markShare
            // The asset keeps its vector data, so the mark stays sharp at every text size.
            Image(resource)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: markSide, height: markSide)
                .foregroundStyle(ink)
                .accessibilityHidden(true)
        }
    }

    /// The agent and a symbol sit on the tint; initials and a mark sit on a neutral surface.
    private var isTinted: Bool {
        switch content {
        case .initials, .image: false
        case .mark, .symbol: true
        }
    }

    private var fill: Color {
        isTinted ? BorealTokens.Colors.primaryContainer : BorealTokens.Colors.surfaceContainerLow
    }

    /// A mark takes the text colour itself: the grey of initials would change the tone of a brand
    /// that allows only black or white.
    private var ink: Color {
        switch content {
        case .mark, .symbol: BorealTokens.Colors.onPrimaryContainer
        case .initials: BorealTokens.Colors.onSurfaceVariant
        case .image: BorealTokens.Colors.onSurface
        }
    }

    private var outline: AnyShape {
        switch shape {
        case .circle: AnyShape(Circle())
        case .roundedSquare:
            AnyShape(RoundedRectangle(cornerRadius: size.squareRadius, style: .continuous))
        }
    }
}

#if DEBUG
    #Preview("Avatars") {
        ComponentSamples.avatars.padding().background(BorealTokens.Colors.surface)
    }
#endif
