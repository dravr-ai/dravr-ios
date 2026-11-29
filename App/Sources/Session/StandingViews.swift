// ABOUTME: The two standing screens: an account waiting to be activated, which can check again, and a suspended one.
// ABOUTME: Both keep a way out; neither calls a route the server answers a waiting account 401.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The waiting screen over its check. When the check finds the account active, the session's
/// state changes and the root opens the shell in place of this screen.
struct PendingScreen: View {
    @State private var check: StandingCheckModel
    @State private var hasChecked = false
    private let signOut: () -> Void

    init(check: StandingCheckModel, signOut: @escaping () -> Void) {
        _check = State(initialValue: check)
        self.signOut = signOut
    }

    var body: some View {
        PendingView(
            isChecking: check.checking.isSaving,
            hasChecked: hasChecked,
            failure: check.checking.error?.apiError,
            checkAgain: {
                Task {
                    await check.recheck()
                    // A check that reached the server and left this screen up found the account
                    // still waiting; a failed one says so on its own line instead.
                    hasChecked = check.checking.error == nil
                }
            },
            signOut: signOut)
    }
}

/// An account waiting for email confirmation or an admin's review.
struct PendingView: View {
    let isChecking: Bool
    /// Whether a check already ran and found the account still waiting.
    let hasChecked: Bool
    /// Why the last check could not reach an answer.
    let failure: APIError?
    let checkAgain: () -> Void
    let signOut: () -> Void

    var body: some View {
        StandingLayout(
            symbol: "hourglass", title: L10n.App.pendingApprovalTitle, message: message,
            failure: failure?.failureMessage
        ) {
            Button(action: checkAgain) {
                Text(isChecking ? L10n.App.checking : L10n.Companion.Session.pendingCheckAgain)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.filled))
            .environment(\.isEnabled, !isChecking)
            Button(action: signOut) {
                Text(L10n.Account.signOut).frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.neutral))
        }
    }

    private var message: LocalizedStringResource {
        hasChecked ? L10n.Companion.Session.stillPending : L10n.Companion.Session.pendingBody
    }
}

/// A suspended account. With its session kept it offers to sign out; when the suspension ended
/// the session it offers to sign in, with another account or once the suspension is lifted.
struct SuspendedView: View {
    let isSignedIn: Bool
    let action: () -> Void

    var body: some View {
        StandingLayout(
            symbol: "nosign", title: L10n.Shell.accountSuspendedTitle, message: L10n.Shell.accountSuspendedBody,
            failure: nil
        ) {
            Button(action: action) {
                Text(isSignedIn ? L10n.Account.signOut : L10n.Companion.Session.signIn)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(isSignedIn ? .neutral : .filled))
        }
    }
}

/// The frame both standing screens share: a symbol, a heading and a message on the page, the
/// actions pinned at the foot.
private struct StandingLayout<Actions: View>: View {
    let symbol: String
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    let failure: LocalizedStringResource?
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(spacing: BorealTokens.Spacing.medium) {
                Image(systemName: symbol)
                    .font(BorealTextStyle.largeTitle.font)
                    .foregroundStyle(BorealTokens.Colors.primary)
                    .accessibilityHidden(true)
                Text(title)
                    .borealText(.title2)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                if let failure {
                    Text(failure)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.error)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, BorealTokens.Spacing.large)
            .padding(.vertical, BorealTokens.Spacing.extraExtraLarge)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: BorealTokens.Spacing.small) { actions }
                .padding(.horizontal, BorealTokens.Spacing.large)
                .padding(.bottom, BorealTokens.Spacing.medium)
        }
        .background(BorealTokens.Colors.surface)
    }
}

#Preview("Pending") {
    PendingView(isChecking: false, hasChecked: false, failure: nil, checkAgain: {}, signOut: {})
}

#Preview("Pending, still waiting") {
    PendingView(isChecking: false, hasChecked: true, failure: nil, checkAgain: {}, signOut: {})
}

#Preview("Pending, check failed") {
    PendingView(isChecking: false, hasChecked: false, failure: .transport(.offline), checkAgain: {}, signOut: {})
}

#Preview("Suspended, signed in") {
    SuspendedView(isSignedIn: true) {}
}

#Preview("Suspended, session ended") {
    SuspendedView(isSignedIn: false) {}
}
