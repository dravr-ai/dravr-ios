// ABOUTME: The signed-out screen: the wordmark, one sentence, why the last session ended, and the one sign-in button.
// ABOUTME: The password is typed on the server's hosted page in the system's web sheet; this screen never sees it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// Sign-in. One button opens the hosted page, which offers every way to sign in itself.
struct SignInView: View {
    /// Why the last session ended, said once; `nil` on a first launch.
    let reason: SignOutReason?
    /// Why the last attempt failed, which outranks the reason.
    let failure: SignInFailure?
    /// Whether the hosted page is open or its code is being redeemed.
    let isSigningIn: Bool
    let signIn: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: BorealTokens.Spacing.large) {
                Text("brand.name")
                    .borealWordmark(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(title)
                    .borealText(.title3)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if let notice {
                    Text(notice)
                        .borealText(.callout)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
                if failure == nil, case .accountDeleted(let receipt) = reason {
                    // Selectable, so the person can copy the id they would quote to support.
                    Text(L10n.Companion.Deletion.receipt(id: receipt.id))
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .textSelection(.enabled)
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
            Button(action: signIn) {
                Text(buttonTitle)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.filled))
            .environment(\.isEnabled, !isSigningIn)
            .padding(.horizontal, BorealTokens.Spacing.large)
            .padding(.bottom, BorealTokens.Spacing.medium)
        }
        .background(BorealTokens.Colors.surface)
    }

    /// The screen's sentence: that the account is gone after a deletion, else the invitation to sign in.
    private var title: LocalizedStringResource {
        if case .accountDeleted = reason {
            return L10n.Companion.Deletion.doneTitle
        }
        return L10n.Companion.Session.signedOutTitle
    }

    private var buttonTitle: LocalizedStringResource {
        if isSigningIn {
            return L10n.Companion.Session.signingIn
        }
        return reason == .sessionExpired ? L10n.Companion.Session.expiredAction : L10n.Companion.Session.signIn
    }

    private var notice: LocalizedStringResource? {
        switch failure {
        case .deviceNotVerified: return L10n.Companion.Session.deviceNotVerified
        case .offline: return L10n.Errors.offline
        case .failed: return L10n.Companion.Session.signInFailed
        case nil: break
        }
        switch reason {
        case .userInitiated: return L10n.Auth.logoutSuccess
        case .sessionExpired: return L10n.Errors.unauthorized
        case .storageUnavailable: return L10n.Companion.Session.storageUnavailable
        case .accountDeleted: return L10n.Companion.Deletion.doneBody
        // A suspension opens the suspended screen, never this one.
        case .accountSuspended, nil: return nil
        }
    }
}

#Preview("First launch") {
    SignInView(reason: nil, failure: nil, isSigningIn: false) {}
}

#Preview("Session expired") {
    SignInView(reason: .sessionExpired, failure: nil, isSigningIn: false) {}
}

#Preview("Account deleted") {
    SignInView(
        reason: .accountDeleted(DeletionReceipt(id: "fb572f1a-4e3b-4f2e-aa07-e5be1769da69", seq: 1, hash: "")),
        failure: nil, isSigningIn: false
    ) {}
}

#Preview("Device not verified") {
    SignInView(reason: nil, failure: .deviceNotVerified, isSigningIn: false) {}
}

#Preview("Signing in") {
    SignInView(reason: .userInitiated, failure: nil, isSigningIn: true) {}
}
