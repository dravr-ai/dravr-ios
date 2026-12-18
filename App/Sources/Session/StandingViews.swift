// ABOUTME: The two standing screens: an account waiting to be activated, which can check again, and a suspended one.
// ABOUTME: Both keep a way out and a way to write to Dravr support; neither calls a route the server answers a waiting account 401.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import DravrFoundation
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
            symbol: "hourglass", title: L10n.App.pendingApprovalTitle, message: String(localized: message),
            failure: failure?.failureMessage
        ) {
            // Waiting is the normal case, so support is a quiet way out under the message, not a
            // third pill competing with the check.
            SupportMailButton(subject: L10n.Companion.Support.subjectPending) {
                Label {
                    Text(L10n.Companion.Support.pendingAction)
                } icon: {
                    Image(systemName: "envelope")
                        .accessibilityHidden(true)
                }
                .borealText(.subheadline)
                .frame(minHeight: ComponentMetrics.minimumHitTarget)
            }
            .buttonStyle(.borderless)
        } actions: {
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

/// A suspended account, its session kept: it says who can lift the suspension and offers to
/// write to them, or to sign out. Once the suspension is lifted, the session check the app runs on
/// returning to the foreground resumes it.
struct SuspendedView: View {
    let signOut: () -> Void

    var body: some View {
        StandingLayout(
            symbol: "nosign", title: L10n.Shell.accountSuspendedTitle,
            message: String(localized: L10n.Companion.Support.suspendedBody(address: SupportContact.address)),
            failure: nil
        ) {
        } actions: {
            // Writing to support is the one thing that can change this screen, so it is the call
            // to action.
            SupportMailButton(subject: L10n.Companion.Support.subjectSuspended) {
                Text(L10n.Companion.Support.email)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.filled))
            Button(action: signOut) {
                Text(L10n.Account.signOut)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.neutral))
        }
    }
}

/// The frame both standing screens share: a symbol, a heading, a message and anything that goes
/// with it on the page, the actions pinned at the foot.
private struct StandingLayout<Extra: View, Actions: View>: View {
    let symbol: String
    let title: LocalizedStringResource
    /// The message, already resolved: as a resource, Text reads it as Markdown and turns an
    /// address in it into a mail link with no subject, beside the button that writes one.
    let message: String
    let failure: LocalizedStringResource?
    @ViewBuilder let extra: Extra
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
                // Selectable, so an address in it can be copied into any mail app.
                Text(verbatim: message)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .textSelection(.enabled)
                if let failure {
                    Text(failure)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.error)
                }
                extra
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, BorealTokens.Spacing.large)
            .padding(.vertical, BorealTokens.Spacing.extraExtraLarge)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
        .pinnedFoot(.page) { actions }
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

#Preview("Suspended") {
    SuspendedView {}
}
