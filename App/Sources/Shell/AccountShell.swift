// ABOUTME: Chooses the signed-in shell: the coach's two tabs for an account that coaches, the athlete's threads otherwise.
// ABOUTME: An account the server does not flag manages_roster is an athlete's and is never asked; a coach is, by the roster.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The shell of a signed-in, active account.
///
/// Whether an account coaches is the server's to say. `manages_roster` is its coach access; the
/// roster route then answers 200 to a coach of at least one active group and 403 to anyone
/// else (no access, or no group to coach), so an athlete-only account sees no coach UI and
/// sends no coach request.
struct AccountShell: View {
    let app: AppModel
    let user: UserInfo

    var body: some View {
        if user.managesRoster {
            CoachGate(app: app, user: user)
        } else {
            SignedInShell(app: app, user: user)
        }
    }
}

/// Asks the roster whether an account with coach access coaches, and shows the shell that answers.
private struct CoachGate: View {
    let app: AppModel
    let user: UserInfo
    @State private var roster: CoachRosterModel

    init(app: AppModel, user: UserInfo) {
        self.app = app
        self.user = user
        _roster = State(initialValue: app.makeCoachRosterModel())
    }

    var body: some View {
        Group {
            switch roster.standing {
            case .unknown:
                LoadingState(String(localized: L10n.Common.loading))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(BorealTokens.Colors.surface)
            case .coach:
                CoachShell(app: app, user: user, roster: roster)
            case .notCoach:
                SignedInShell(app: app, user: user)
            case .unreadable:
                ContentState(
                    .failure, symbol: "exclamationmark.bubble",
                    title: String(localized: L10n.Companion.Coach.Athletes.loadFailed)
                ) {
                    Button(String(localized: L10n.Common.retry)) {
                        Task { await roster.load() }
                    }
                    .buttonStyle(BorealPillButtonStyle(.filled))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(BorealTokens.Colors.surface)
            }
        }
        .task {
            guard roster.roster.isIdle else {
                return
            }
            await roster.load()
        }
    }
}
