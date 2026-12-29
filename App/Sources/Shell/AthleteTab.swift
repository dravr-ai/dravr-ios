// ABOUTME: The athlete's three tabs, Today, Plan and Dravr, and the page the first two are drawn on.
// ABOUTME: A page is a root of its own navigation stack, under a large title, pulled to be read again.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The places of the athlete's shell. The app opens on ``today``.
enum AthleteTab: Hashable {
    /// The day: its check-in, its session and what was done.
    case today
    /// The weeks of their plan, whose sessions open to be changed.
    case plan
    /// Their thread with Dravr, or the list of their threads.
    case dravr
}

/// A tab's page of training: `content` under a large title, scrolled and pulled to refresh.
struct TrainingPage<Content: View>: View {
    let title: LocalizedStringResource
    let refresh: @Sendable () async -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
                content
            }
            .padding(.horizontal, BorealTokens.Spacing.medium)
            .padding(.vertical, BorealTokens.Spacing.small)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable { await refresh() }
        .background(BorealTokens.Colors.surface)
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.large)
    }
}

#if DEBUG
    #Preview {
        NavigationStack {
            TrainingPage(title: L10n.Companion.Today.tabToday, refresh: {}, content: { WordmarkView() })
        }
    }
#endif
