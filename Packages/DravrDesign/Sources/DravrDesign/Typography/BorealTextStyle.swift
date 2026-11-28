// ABOUTME: The text roles of the native companion, each bound to a system text style so Dynamic Type applies.
// ABOUTME: Caption 2 is reachable only through its two permitted roles, which is how the 12 pt floor is kept.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A text role. Every role is SF at a system text style; none carries a size of its own, so each
/// platform (iPhone, Apple Watch, Mac) draws a role at the size it gives that text style.
///
/// The floor is `caption` (12 pt on iPhone at the default size). The 11 pt `caption2` style is allowed for
/// exactly two things, a time inside a message bubble and a legend on the watch, so it has no case
/// of its own: use `bubbleTimestamp` or `watchLegend`.
///
/// ```swift
/// Text(verbatim: message.body).borealText(.body)
/// ```
public enum BorealTextStyle: CaseIterable, Sendable {
    /// The largest title of a screen.
    case largeTitle
    /// A first-level title.
    case title
    /// A second-level title.
    case title2
    /// A third-level title.
    case title3
    /// A heading over a block of content.
    case headline
    /// Reading text.
    case body
    /// Secondary reading text.
    case callout
    /// A label beside or under a value.
    case subheadline
    /// Interface text: a row's detail, a helper line.
    case footnote
    /// The smallest general text, at the 12 pt floor.
    case caption
    /// The time inside a message bubble, the first of the two uses of Caption 2.
    case bubbleTimestamp
    /// A legend on the watch, the second of the two uses of Caption 2.
    case watchLegend

    /// The system text style the role scales with.
    public var textStyle: Font.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .body: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption
        case .bubbleTimestamp, .watchLegend: .caption2
        }
    }

    /// The role's font: SF at the role's text style.
    public var font: Font { .system(textStyle) }
}

extension View {
    /// Sets the text of this view in a Boreal text role.
    public func borealText(_ style: BorealTextStyle) -> some View {
        font(style.font)
    }
}
