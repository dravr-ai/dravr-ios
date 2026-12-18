// ABOUTME: A failed provider sign-in: what failed, why when it is known, and the ways on, each named for what it does.
// ABOUTME: A plain view over the failure AccountSignInModel decided; the first way on is the one filled button.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// A failed sign-in: what failed, why when it is known, then the ways on, each named for what it
/// does: the provider's own page while it was not tried or when only it helps, the card's
/// authorization where it has one, and a retry. The first of them is the one filled button; the
/// order is the platform's, the same as the web's failure.
struct SignInFailureView: View {
    let failure: AccountSignInFailure
    let provider: String
    /// Whether the retry opens the provider's page again (a sign-in a link started there) rather
    /// than the credentials.
    let retriesOnProviderPage: Bool
    let openProviderPage: () -> Void
    let authorize: () -> Void
    let retry: () -> Void

    var body: some View {
        ContentState(
            .failure, symbol: "person.crop.circle.badge.exclamationmark",
            title: String(localized: L10n.Companion.Sources.SignIn.failedTitle(provider: provider)),
            message: AccountSignInWording.failure(failure, provider: provider)
        ) {
            VStack(spacing: BorealTokens.Spacing.small) {
                if failure.offersProviderPage {
                    Button(action: openProviderPage) {
                        Text(L10n.App.signInOnProviderPage(provider: provider)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BorealPillButtonStyle(.filled))
                }
                if failure.authorization != nil {
                    authorization
                }
                if failure.offersRetry {
                    Button(action: retry) {
                        Text(retryLabel).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BorealPillButtonStyle(retryLeads ? .filled : .tonal))
                }
            }
        }
    }

    /// The authorization's button, with what it means under it: it opens the provider's own
    /// approval, which the person may not tell apart from its sign-in page by the name alone.
    private var authorization: some View {
        VStack(spacing: BorealTokens.Spacing.extraSmall) {
            Button(action: authorize) {
                Text(L10n.Companion.Sources.SignIn.authorize(provider: provider)).frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(failure.offersProviderPage ? .tonal : .filled))
            Text(L10n.Companion.Sources.SignIn.authorizeHint(provider: provider))
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The retry leads only when it is the one way on.
    private var retryLeads: Bool {
        !failure.offersProviderPage && failure.authorization == nil
    }

    private var retryLabel: LocalizedStringResource {
        retriesOnProviderPage
            ? L10n.App.signInOnProviderPage(provider: provider) : L10n.Companion.Sources.SignIn.retryPassword
    }
}

#Preview("Not remembered") {
    SignInFailureView(
        failure: AccountSignInFailure(cause: .notRemembered, offersProviderPage: true, authorization: .garmin),
        provider: "Garmin", retriesOnProviderPage: false, openProviderPage: {}, authorize: {}, retry: {})
}

#Preview("Failure with every way on") {
    SignInFailureView(
        failure: AccountSignInFailure(
            cause: .turnedDown(reason: "Invalid credentials"), offersProviderPage: true, authorization: .strava),
        provider: "Strava", retriesOnProviderPage: false, openProviderPage: {}, authorize: {}, retry: {})
}

#Preview("Page failed, authorization next") {
    SignInFailureView(
        failure: AccountSignInFailure(cause: .providerPageFailed, offersProviderPage: false, authorization: .strava),
        provider: "Strava", retriesOnProviderPage: false, openProviderPage: {}, authorize: {}, retry: {})
}
