// ABOUTME: What a screen shows when it has no content to show: loading, nothing yet, or a failure with a way out.
// ABOUTME: Each state is centred content with one VoiceOver element for its text; the failure can carry one retry button.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The state of a screen while its content loads.
///
/// ```swift
/// LoadingState(loadingLabel)
/// ```
public struct LoadingState: View {
    private let label: String

    /// Creates a loading state. `label` says what is loading, on screen and to VoiceOver.
    public init(_ label: String) {
        self.label = label
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(spacing: BorealTokens.Spacing.smMd) {
            ProgressView()
            Text(verbatim: label)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(BorealTokens.Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The state of a screen with nothing to show, or with a failure to show.
///
/// It is centred while it fits and scrolls when it does not, as a long message at the largest text
/// sizes: its button can be reached at every size.
///
/// ```swift
/// ContentState(.empty, symbol: "bubble.left", title: emptyTitle, message: emptyMessage)
/// ContentState(.failure, symbol: "wifi.slash", title: errorTitle, message: errorMessage) {
///     Button(retryLabel, action: reload)
/// }
/// ```
public struct ContentState<Action: View>: View {
    /// Why there is no content.
    public enum Kind: Sendable, Equatable {
        /// Nothing exists yet.
        case empty
        /// Loading it failed.
        case failure
    }

    private let kind: Kind
    private let symbol: String
    private let title: String
    private let message: String?
    private let action: Action

    /// Creates a state.
    ///
    /// - Parameters:
    ///   - kind: Empty, or a failure; a failure tints the symbol.
    ///   - symbol: The SF Symbol over the title.
    ///   - title: What happened, in a few words.
    ///   - message: What it means and what the person can do.
    ///   - action: One button, drawn as the filled pill: retry, or the first step.
    public init(
        _ kind: Kind, symbol: String, title: String, message: String? = nil, @ViewBuilder action: () -> Action
    ) {
        self.kind = kind
        self.symbol = symbol
        self.title = title
        self.message = message
        self.action = action()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        ViewThatFits(in: .vertical) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var content: some View {
        VStack(spacing: BorealTokens.Spacing.medium) {
            VStack(spacing: BorealTokens.Spacing.small) {
                Image(systemName: symbol)
                    .font(BorealTextStyle.title.font)
                    .foregroundStyle(kind == .failure ? BorealTokens.Colors.error : BorealTokens.Colors.outline)
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .borealText(.headline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let message, !message.isEmpty {
                    Text(verbatim: message)
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            action
                .buttonStyle(BorealPillButtonStyle(.filled))
        }
        .padding(BorealTokens.Spacing.large)
    }
}

extension ContentState where Action == EmptyView {
    /// Creates a state with no button.
    public init(_ kind: Kind, symbol: String, title: String, message: String? = nil) {
        self.init(kind, symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

#if DEBUG
    #Preview("Loading") {
        ComponentSamples.loading.background(BorealTokens.Colors.surface)
    }

    #Preview("Empty") {
        ComponentSamples.empty.background(BorealTokens.Colors.surface)
    }

    #Preview("Failure") {
        ComponentSamples.failure.background(BorealTokens.Colors.surface)
    }
#endif
