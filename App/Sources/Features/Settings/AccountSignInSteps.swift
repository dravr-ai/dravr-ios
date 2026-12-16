// ABOUTME: The steps of an account sign-in drawn in its sheet: credentials, second factor, code, phone and the failure.
// ABOUTME: Plain views over the phase AccountSignInModel publishes; each hands back what the person typed or chose.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The provider's credentials form. The password is a secure field: what is typed is handed over
/// once and the form forgets it. Neither field names a content type: these are the provider's
/// credentials, never Dravr's, so the system must not offer to save them under Dravr's domain
/// beside the Dravr sign-in, nor fill Dravr's into them.
struct AccountCredentialsForm: View {
    let target: AccountSignInTarget
    let submit: (AccountCredentials) -> Void
    @State private var identifier = ""
    @State private var password = ""
    @FocusState private var focused: Field?

    /// The two fields, which the keyboard's return key moves between.
    private enum Field {
        case identifier
        case password
    }

    var body: some View {
        Form {
            Section {
                TextField(text: $identifier, prompt: .fieldPrompt(AccountSignInWording.placeholder(target))) {
                    Text(AccountSignInWording.identifierLabel(target.identifier))
                }
                .keyboardType(target.identifier == .email ? .emailAddress : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused, equals: .identifier)
                .submitLabel(.next)
                .onSubmit { focused = .password }
                SecureField(text: $password, prompt: .fieldPrompt(L10n.Common.password)) {
                    Text(L10n.Common.password)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused, equals: .password)
                .submitLabel(.go)
                .onSubmit(send)
                Button(action: send) {
                    Text(L10n.Shell.sciotteLogIn).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
                .environment(\.isEnabled, credentials.isComplete)
            } header: {
                SectionHeader(String(localized: AccountSignInWording.title(target)))
            } footer: {
                SettingsFooter(L10n.Shell.sciotteEncrypted)
            }
            .borealText(.body)
            .settingsRow()
        }
        .settingsForm()
    }

    private var credentials: AccountCredentials {
        AccountCredentials(identifier: identifier.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
    }

    private func send() {
        let typed = credentials
        guard typed.isComplete else {
            return
        }
        password = ""
        submit(typed)
    }
}

/// The provider's second-factor methods, one button each, in the provider's own words.
struct TwoFactorChoiceForm: View {
    let options: [TwoFactorOption]
    let choose: (TwoFactorOption) -> Void

    var body: some View {
        Form {
            Section {
                ForEach(options, id: \.id) { option in
                    Button {
                        choose(option)
                    } label: {
                        Text(verbatim: option.label).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BorealPillButtonStyle(.tonal))
                }
            } header: {
                SectionHeader(String(localized: L10n.Shell.sciotteChooseVerification))
            }
            .settingsRow()
        }
        .settingsForm()
    }
}

/// The code the provider sent.
struct SignInCodeForm: View {
    let provider: String
    let rejected: Bool
    let submit: (String) -> Void
    @State private var code = ""

    var body: some View {
        Form {
            Section {
                TextField(text: $code, prompt: .fieldPrompt(L10n.Shell.sciotteVerificationCode)) {
                    Text(L10n.Shell.sciotteVerificationCode)
                }
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .onSubmit(send)
                Button(action: send) {
                    Text(L10n.Shell.sciotteVerify).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
                .environment(\.isEnabled, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } header: {
                SectionHeader(String(localized: L10n.Shell.sciotteVerificationRequired))
            } footer: {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                    SettingsFooter(L10n.Shell.sciotteEnterCodeFrom(provider: provider))
                    if rejected {
                        FailureLine(text: L10n.Shell.sciotteCodeRejected)
                    }
                }
            }
            .borealText(.body)
            .settingsRow()
        }
        .settingsForm()
    }

    private func send() {
        let typed = code
        code = ""
        submit(typed)
    }
}

/// The provider waits on the person's phone: a tap of Yes, or a tap of the number it shows.
struct PhonePromptView: View {
    /// The number to tap; `nil` when the provider only waits for an approval.
    let number: String?
    /// Leaves a number match for the provider's other methods; `nil` while the provider only waits.
    let useAnotherMethod: (() -> Void)?
    /// Whether that was asked already.
    let anotherMethodAsked: Bool

    var body: some View {
        VStack(spacing: BorealTokens.Spacing.medium) {
            if let number {
                Text(verbatim: number)
                    .borealText(.largeTitle)
                    .foregroundStyle(BorealTokens.Colors.primary)
                    .accessibilityLabel(Text(L10n.Shell.sciotteTapMatchingNumber))
                    .accessibilityValue(Text(verbatim: number))
                Text(L10n.Shell.sciotteTapNumber)
                    .borealText(.headline)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text(L10n.Shell.sciotteCheckPhone)
                    .borealText(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(L10n.Shell.sciotteTapYes)
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            ProgressView()
                .accessibilityLabel(Text(L10n.Shell.sciotteWaitingForTap))
            if let useAnotherMethod {
                Button(action: useAnotherMethod) {
                    Text(L10n.Shell.sciotteUseAnotherMethod)
                }
                .buttonStyle(BorealPillButtonStyle(.tonal))
                .environment(\.isEnabled, !anotherMethodAsked)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(BorealTokens.Colors.onSurface)
        .padding(BorealTokens.Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A failed sign-in: what happened, then the ways on: the provider's own page while it was not
/// tried or when only it helps, the card's authorization where it has one, and a retry.
struct SignInFailureView: View {
    let failure: AccountSignInFailure
    let provider: String
    let openProviderPage: () -> Void
    let authorize: () -> Void
    let retry: () -> Void

    var body: some View {
        ContentState(
            .failure, symbol: "person.crop.circle.badge.exclamationmark",
            title: String(localized: L10n.Shell.sciotteLoginFailed),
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
                    Button(action: authorize) {
                        Text(L10n.App.continueWithProvider(provider: provider)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BorealPillButtonStyle(failure.offersProviderPage ? .tonal : .filled))
                }
                if failure.offersRetry {
                    Button(action: retry) {
                        Text(L10n.Common.retry).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BorealPillButtonStyle(.tonal))
                }
            }
        }
    }
}

/// The words of an account sign-in, chosen from what the model decided.
enum AccountSignInWording {
    /// The heading of the credentials form.
    static func title(_ target: AccountSignInTarget) -> LocalizedStringResource {
        switch target {
        case .strava: L10n.Shell.sciotteStravaAccount
        case .garmin: L10n.Shell.sciotteGarminAccount
        case .trainingpeaks: L10n.Shell.sciotteTrainingPeaksAccount
        case .coros: L10n.Shell.sciotteCorosAccount
        }
    }

    /// The account field's prompt, in the provider's terms.
    static func placeholder(_ target: AccountSignInTarget) -> LocalizedStringResource {
        switch target {
        case .strava: L10n.Shell.stravaEmail
        case .garmin: L10n.Shell.garminEmail
        case .trainingpeaks: L10n.Shell.trainingpeaksUsername
        case .coros: L10n.Shell.corosEmail
        }
    }

    /// The account field's label.
    static func identifierLabel(_ identifier: AccountIdentifier) -> LocalizedStringResource {
        switch identifier {
        case .email: L10n.Common.email
        case .username: L10n.Common.username
        case .emailOrUsername: L10n.Common.emailOrUsername
        }
    }

    /// What a failure says under its title.
    static func failure(_ failure: AccountSignInFailure, provider: String) -> String {
        switch failure.cause {
        case .turnedDown(let reason):
            return turnedDown(reason: reason, provider: provider)
        case .verificationRefused:
            return String(localized: L10n.App.verificationFailed)
        case .codeRefused:
            return String(localized: L10n.Shell.sciotteVerificationFailed)
        case .expired:
            return String(localized: L10n.Hosted.Common.signInExpired)
        case .challenged:
            return String(localized: L10n.Hosted.Common.signInChallenged(value0: provider))
        case .takeoverEnded:
            return String(localized: L10n.Shell.sciotteTakeoverEnded(provider: provider))
        case .handOverRefused:
            return String(localized: L10n.Auth.loginFailed)
        case .notRemembered:
            return String(localized: L10n.Shell.sciotteNotRemembered(provider: provider))
        case .unavailable, .providerPageFailed:
            return String(localized: L10n.Companion.Sources.connectFailed(provider: provider))
        case .refused(let error, let step):
            let fallback =
                step == .credentials
                ? L10n.Companion.Sources.connectFailed(provider: provider) : L10n.Shell.sciotteVerificationFailed
            return String(localized: SettingsWording.failure(error, otherwise: fallback))
        }
    }

    /// What a sign-in the provider turned down says: the provider's own words when it gave some,
    /// then what to do about it.
    private static func turnedDown(reason: String?, provider: String) -> String {
        let advice = String(localized: L10n.Shell.sciotteTurnedDownAdvice)
        guard let quoted = reason?.trimmingCharacters(in: .whitespacesAndNewlines), !quoted.isEmpty else {
            return advice
        }
        return String(localized: L10n.Shell.sciotteTurnedDownReason(provider: provider, reason: quoted)) + " " + advice
    }
}

#Preview("Credentials") {
    AccountCredentialsForm(target: .garmin) { _ in }
}

#Preview("Second factor") {
    TwoFactorChoiceForm(options: [TwoFactorOption(id: "sms", label: "Text message")]) { _ in }
}

#Preview("Code refused") {
    SignInCodeForm(provider: "COROS", rejected: true) { _ in }
}

#Preview("Number match") {
    PhonePromptView(number: "42", useAnotherMethod: {}, anotherMethodAsked: false)
}

#Preview("Not remembered") {
    SignInFailureView(
        failure: AccountSignInFailure(cause: .notRemembered, offersProviderPage: true, authorization: .garmin),
        provider: "Garmin", openProviderPage: {}, authorize: {}, retry: {})
}

#Preview("Failure with every way on") {
    SignInFailureView(
        failure: AccountSignInFailure(
            cause: .turnedDown(reason: "Invalid credentials"), offersProviderPage: true, authorization: .strava),
        provider: "Strava", openProviderPage: {}, authorize: {}, retry: {})
}
