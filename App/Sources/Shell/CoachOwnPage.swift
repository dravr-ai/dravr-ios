// ABOUTME: The coach's page « Moi »: their own thread, where the morning brief and the answers given in private land.
// ABOUTME: A coach who trains gets the athlete's Today strip, over the composer or at the foot while the thread is read.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The coach's own side.
///
/// It hosts the athlete's thread as it is, without the thread's title: the bar over it belongs to
/// both of the coach's pages. The thread is found ahead of the swipe, but a coach who has none gets
/// one opened only once they are here, since opening it writes on the server. The strip is the
/// coach's one way to their Today, so it stays at the page's foot while the thread is read or
/// could not be.
struct CoachOwnPage: View {
    let app: AppModel
    let thread: PersonalThreadStore
    /// The Today strip; `nil` for a coach who does not train.
    let strip: TodayStripButton?
    /// Whether this is the page on screen, with no athlete's room over it.
    let isShown: Bool
    /// Opens the conversation a turn moved the coach to.
    let follow: (_ conversationID: String) -> Void

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BorealTokens.Colors.surface)
            .environment(\.isPageShown, isShown)
            .task(id: isShown) {
                if isShown {
                    await thread.open()
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch thread.state {
        case .idle, .loading, .absent:
            LoadingState(String(localized: L10n.Common.loading))
                .safeAreaInset(edge: .bottom) { stripDock }
        case .failed:
            ContentState(
                .failure, symbol: "exclamationmark.bubble", title: String(localized: L10n.Companion.Thread.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await thread.open() }
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
            .safeAreaInset(edge: .bottom) { stripDock }
        case .loaded(let address):
            ThreadHost(app: app, address: address, strip: strip, showsTitle: false, follow: follow)
                .id(address.id)
        }
    }

    /// The strip on its own at the page's foot, where the thread's dock would hold it.
    @ViewBuilder private var stripDock: some View {
        if let strip {
            strip
                .padding(.horizontal, BorealTokens.Spacing.smMd)
                .padding(.bottom, BorealTokens.Spacing.small)
        }
    }
}
