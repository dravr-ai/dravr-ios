// ABOUTME: The foot of a page or a sheet: its buttons pinned under a scrolling body, on the Boreal surface.
// ABOUTME: One modifier owns the bar, its margins and its background, so the body never shows through around a button.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

// The watch pins no buttons under a body, so the foot exists on the phone and the Mac alone.
#if !os(watchOS)
    public import SwiftUI

    /// What a pinned foot ends, which sets the margins around its buttons.
    public enum PinnedFootMargins: Sendable, Equatable, CaseIterable {
        /// A full page of centred or running text, such as sign-in.
        case page
        /// A sheet's form or rows.
        case sheet

        var horizontal: CGFloat {
            switch self {
            case .page: BorealTokens.Spacing.large
            case .sheet: BorealTokens.Spacing.medium
            }
        }

        var bottom: CGFloat {
            switch self {
            case .page: BorealTokens.Spacing.medium
            case .sheet: BorealTokens.Spacing.small
            }
        }
    }

    extension View {
        /// Pins `buttons`, one under the other, at the foot of this scrolling view.
        ///
        /// The foot is opaque down to the screen's edge: under the system's bar alone, the body's
        /// text shows through around a pill button.
        ///
        /// ```swift
        /// ScrollView { page }
        ///     .pinnedFoot(.page) {
        ///         Button(action: signIn) { Text(signInTitle).frame(maxWidth: .infinity) }
        ///             .buttonStyle(BorealPillButtonStyle(.filled))
        ///     }
        /// ```
        public func pinnedFoot(
            _ margins: PinnedFootMargins, @ViewBuilder buttons: () -> some View
        ) -> some View {
            safeAreaBar(edge: .bottom) {
                PinnedFoot(margins: margins, buttons: buttons)
            }
        }
    }

    /// The foot itself, as `pinnedFoot(_:buttons:)` pins it.
    struct PinnedFoot<Buttons: View>: View {
        private let margins: PinnedFootMargins
        private let buttons: Buttons

        init(margins: PinnedFootMargins, @ViewBuilder buttons: () -> Buttons) {
            self.margins = margins
            self.buttons = buttons()
        }

        var body: some View {
            VStack(spacing: BorealTokens.Spacing.small) { buttons }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, margins.horizontal)
                .padding(.top, BorealTokens.Spacing.small)
                .padding(.bottom, margins.bottom)
                // A colour given as a style also fills the safe area under the foot; a view would not.
                .background(BorealTokens.Colors.surface)
        }
    }

    #if DEBUG
        #Preview("Pinned foot") {
            ScrollView {
                Text(verbatim: String(repeating: "The body scrolls under the foot. ", count: 80)).padding()
            }
            .background(BorealTokens.Colors.surface)
            .pinnedFoot(.page) {
                Button {
                } label: {
                    Text(verbatim: "Agree and continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
        }
    #endif
#endif
