// ABOUTME: The person's own thread before its first message: what the thread is for, and the starters to begin with.
// ABOUTME: Sits at the foot of the thread, over the composer, its starters drawn as the transcript draws a reply's choices.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The start of the person's own thread, while it holds no message.
///
/// It sits where the thread's newest lines will, at the foot above the composer, read from the
/// leading edge like the agent's prose: the agent's mark, a heading, one line on what the thread
/// is for, then the starters the server offers, as the tonal pills a reply's choices are. Without
/// starters the composer below is the way in. It scrolls when it outgrows the screen at the
/// largest text sizes.
///
/// ```swift
/// ThreadStart(title: title, message: message, startersTitle: lead, starters: choices)
/// ```
public struct ThreadStart: View {
    private let title: String
    private let message: String
    private let startersTitle: String
    private let starters: [ReplyChoices.Choice]

    /// Creates the start of a thread.
    ///
    /// - Parameters:
    ///   - title: The heading: what to ask and of whom.
    ///   - message: What the thread is for, in one line.
    ///   - startersTitle: The line over the starters.
    ///   - starters: The starters the server offers, in its order; none draws neither them nor
    ///     their line.
    public init(title: String, message: String, startersTitle: String, starters: [ReplyChoices.Choice]) {
        self.title = title
        self.message = message
        self.startersTitle = startersTitle
        self.starters = starters
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.medium) {
                BorealAvatar(.mark, size: .title)
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    Text(verbatim: title)
                        .borealText(.headline)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: message)
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
                .fixedSize(horizontal: false, vertical: true)
                if !starters.isEmpty {
                    ReplyChoices(title: startersTitle, choices: starters)
                }
            }
            .padding(.horizontal, BorealTokens.Spacing.medium)
            .padding(.vertical, BorealTokens.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Held at the foot, by the composer, while it fits; scrolled from there when it does not.
        .defaultScrollAnchor(.bottom, for: .alignment)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .scrollBounceBehavior(.basedOnSize)
    }
}

#if DEBUG
    #Preview("Thread start") {
        ThreadStart(
            title: "Ask Dravr about your training", message: "Dravr reads your training and answers here.",
            startersTitle: "Or start here",
            starters: ["Finish my profile", "Connect my watch", "Fuel a long ride"].enumerated().map { index, label in
                ReplyChoices.Choice(id: index, label: label, opensLink: false) {}
            }
        )
        .background(BorealTokens.Colors.surface)
    }

    #Preview("Thread start, no starters") {
        ThreadStart(
            title: "Ask Dravr about your training", message: "Dravr reads your training and answers here.",
            startersTitle: "Or start here", starters: []
        )
        .background(BorealTokens.Colors.surface)
    }
#endif
