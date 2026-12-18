// ABOUTME: The steps of an account sign-in drawn in its sheet: credentials, second factor, code and phone.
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
///
/// Asking for another service's password is what a phishing page does, so the form says whose
/// account it asks for, why Dravr asks and what happens to what is typed before its first field
/// (``CredentialsIntro``), where it is read before anything is typed.
struct AccountCredentialsForm: View {
    let target: AccountSignInTarget
    /// The provider's name, as its card spells it.
    let provider: String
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
                    Text(L10n.Companion.Sources.SignIn.action).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
                .environment(\.isEnabled, credentials.isComplete)
            } header: {
                CredentialsIntro(target: target, provider: provider)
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

/// What the credentials form says before its fields: the provider's tile, why Dravr asks for the
/// account, and what happens to the credentials. Centred under the tile, and flush with the
/// fields at the accessibility text sizes, where centred lines of a few words each are hard to read.
private struct CredentialsIntro: View {
    /// The largest text size the tile grows at: it is decoration, and past this size it would
    /// take the screen the sentences and the fields need.
    private static let largestTileSize = DynamicTypeSize.xxxLarge

    let target: AccountSignInTarget
    let provider: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        VStack(alignment: isAccessibilitySize ? .leading : .center, spacing: BorealTokens.Spacing.smMd) {
            ProviderTile(mark: ProviderMark(cardKey: target.cardKey), provider: provider, size: .row)
                .dynamicTypeSize(...Self.largestTileSize)
            VStack(alignment: isAccessibilitySize ? .leading : .center, spacing: BorealTokens.Spacing.small) {
                Text(L10n.Companion.Sources.SignIn.why(provider: provider))
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                Text(L10n.Shell.sciotteEncrypted)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
        .multilineTextAlignment(isAccessibilitySize ? .leading : .center)
        .frame(maxWidth: .infinity, alignment: isAccessibilitySize ? .leading : .center)
        .padding(.bottom, BorealTokens.Spacing.small)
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
                SectionHeader(String(localized: L10n.Companion.Sources.SignIn.verificationRequired))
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

/// The words of an account sign-in, chosen from what the model decided.
enum AccountSignInWording {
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

    /// What a failure says under its title, which already says that the sign-in failed: why, when
    /// it is known.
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
        case .notRemembered:
            return String(localized: L10n.Shell.sciotteNotRemembered(provider: provider))
        case .unavailable, .providerPageFailed, .handOverRefused:
            return String(localized: stoppedShort(failure.cause, provider: provider))
        case .refused(let error, let step):
            let fallback =
                step == .credentials
                ? L10n.Companion.Sources.connectFailed(provider: provider) : L10n.Shell.sciotteVerificationFailed
            return String(localized: SettingsWording.failure(error, otherwise: fallback))
        }
    }

    /// What a sign-in that stopped short of the provider's data says: its page's refusal, its page
    /// that could not be used, or, for ``AccountSignInFailure/Cause/unavailable``, a sign-in that
    /// could not finish for a reason that is not what the person typed. Only those three reach it.
    private static func stoppedShort(_ cause: AccountSignInFailure.Cause, provider: String)
        -> LocalizedStringResource
    {
        switch cause {
        case .handOverRefused: L10n.Companion.Sources.SignIn.pageRefused(provider: provider)
        case .providerPageFailed: L10n.Companion.Sources.SignIn.pageFailed(provider: provider)
        default: L10n.Companion.Sources.SignIn.unavailable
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
    AccountCredentialsForm(target: .strava, provider: "Strava") { _ in }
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
