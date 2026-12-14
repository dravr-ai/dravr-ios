// ABOUTME: The sheets a connect opens before or instead of the provider's page: its notice and consents, and Intervals.icu.
// ABOUTME: Each returns what the person agreed to or typed; the data-sources screen runs the connect with it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The provider's notice, which must be accepted, and the consents it offers unticked.
struct ConnectTermsSheet: View {
    let notice: ProviderNotice?
    let offered: [OfferedConsent]
    let proceed: (ConnectConsents) -> Void
    @State private var accepted = false
    @State private var ticked: Set<OfferedConsent> = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let notice {
                    Section {
                        Text(Self.body(of: notice))
                            .borealText(.subheadline)
                            .foregroundStyle(BorealTokens.Colors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                        StackedControl {
                            Toggle(isOn: $accepted) {
                                Self.consentWords(of: notice)
                            }
                        } words: {
                            Self.consentWords(of: notice)
                        }
                    }
                    .settingsRow()
                }
                if !offered.isEmpty {
                    Section {
                        ForEach(offered, id: \.self) { consent in
                            StackedControl {
                                Toggle(isOn: tick(consent)) {
                                    Self.offerWords(of: consent)
                                }
                            } words: {
                                Self.offerWords(of: consent)
                            }
                        }
                    } header: {
                        Text(L10n.Providers.GarminConsent.intro)
                            .borealText(.footnote)
                            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .settingsRow()
                }
            }
            .settingsForm()
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button {
                    proceed(ConnectConsents(noticeAccepted: notice != nil && accepted, offered: ticked))
                } label: {
                    Text(L10n.Providers.GarminConsent.continue).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
                .environment(\.isEnabled, notice == nil || accepted)
                .padding(.horizontal, BorealTokens.Spacing.medium)
                .padding(.bottom, BorealTokens.Spacing.small)
            }
        }
        .tint(BorealTokens.Colors.primary)
    }

    private var title: LocalizedStringResource {
        guard let notice else {
            return L10n.Providers.GarminConsent.title
        }
        return switch notice {
        case .trainingPeaks: L10n.Providers.TrainingpeaksNotice.title
        case .coros: L10n.Providers.CorosNotice.title
        case .whoop: L10n.Providers.WhoopNotice.title
        }
    }

    private func tick(_ consent: OfferedConsent) -> Binding<Bool> {
        Binding {
            ticked.contains(consent)
        } set: { isOn in
            if isOn {
                ticked.insert(consent)
            } else {
                ticked.remove(consent)
            }
        }
    }

    private static func body(of notice: ProviderNotice) -> LocalizedStringResource {
        switch notice {
        case .trainingPeaks: L10n.Providers.TrainingpeaksNotice.body
        case .coros: L10n.Providers.CorosNotice.body
        case .whoop: L10n.Providers.WhoopNotice.body
        }
    }

    private static func consent(of notice: ProviderNotice) -> LocalizedStringResource {
        switch notice {
        case .trainingPeaks: L10n.Providers.TrainingpeaksNotice.consent
        case .coros: L10n.Providers.CorosNotice.consent
        case .whoop: L10n.Providers.WhoopNotice.consent
        }
    }

    /// The words of the notice's switch, which every text size shows whole.
    private static func consentWords(of notice: ProviderNotice) -> some View {
        Text(consent(of: notice))
            .borealText(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The words of an offered consent's switch: its label and the hint under it.
    private static func offerWords(of consent: OfferedConsent) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(label(of: consent))
                .borealText(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            SettingsFooter(hint(of: consent))
        }
    }

    private static func label(of consent: OfferedConsent) -> LocalizedStringResource {
        consent == .garminWorkoutTransfer
            ? L10n.Providers.GarminConsent.transferLabel : L10n.Providers.GarminConsent.aiLabel
    }

    private static func hint(of consent: OfferedConsent) -> LocalizedStringResource {
        consent == .garminWorkoutTransfer
            ? L10n.Providers.GarminConsent.transferHint : L10n.Providers.GarminConsent.aiHint
    }
}

/// What the Intervals.icu sheet asks the screen to do.
enum IntervalsChoice {
    /// Run Intervals.icu's authorization.
    case authorize
    /// Link with this athlete id and API key.
    case link(athleteID: String, apiKey: String)
}

/// Intervals.icu: its authorization, its API-key form, or both, as the card's path says.
struct IntervalsSheet: View {
    let path: IntervalsConnectPath
    let model: DataSourcesModel
    let choose: (IntervalsChoice) -> Void
    @State private var athleteID = ""
    @State private var apiKey = ""
    @State private var isKeyVisible = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if path != .key {
                    Section {
                        Button {
                            choose(.authorize)
                        } label: {
                            Text(L10n.Shell.intervalsAuthorizeAction).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(BorealPillButtonStyle(.filled))
                    } footer: {
                        SettingsFooter(L10n.Shell.intervalsAuthorizeHint)
                    }
                    .settingsRow()
                }
                if path != .authorize {
                    keyForm
                }
            }
            .settingsForm()
            .navigationTitle(Text(L10n.Shell.intervalsConnectTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .tint(BorealTokens.Colors.primary)
    }

    private var keyForm: some View {
        Section {
            TextField(text: $athleteID, prompt: .fieldPrompt(L10n.Shell.intervalsAthleteId)) {
                Text(L10n.Shell.intervalsAthleteId)
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            HStack {
                Group {
                    if isKeyVisible {
                        TextField(text: $apiKey, prompt: .fieldPrompt(L10n.Shell.intervalsApiKeyPlaceholder)) {
                            Text(L10n.Shell.intervalsApiKeyLabel)
                        }
                    } else {
                        SecureField(text: $apiKey, prompt: .fieldPrompt(L10n.Shell.intervalsApiKeyPlaceholder)) {
                            Text(L10n.Shell.intervalsApiKeyLabel)
                        }
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                Button {
                    isKeyVisible.toggle()
                } label: {
                    Image(systemName: isKeyVisible ? "eye.slash" : "eye")
                        .frame(
                            minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget
                        )
                        // A plain button takes a tap only on what it draws: the whole frame is its target.
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .accessibilityLabel(
                    Text(isKeyVisible ? L10n.Shell.intervalsHideApiKey : L10n.Shell.intervalsShowApiKey))
            }
            Button {
                choose(.link(athleteID: athleteID.trimmed, apiKey: apiKey.trimmed))
            } label: {
                Text(model.action.isSaving ? L10n.Shell.intervalsVerifying : L10n.Shell.intervalsConnectAction)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(path == .key ? .filled : .tonal))
            .environment(
                \.isEnabled, !athleteID.trimmed.isEmpty && !apiKey.trimmed.isEmpty && !model.action.isSaving)
        } header: {
            if path == .choose {
                SectionHeader(String(localized: L10n.Shell.intervalsCoachKeyAction))
            }
        } footer: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                SettingsFooter(path == .choose ? L10n.Shell.intervalsCoachKeyHelp : L10n.Shell.intervalsCredentialsHelp)
                if model.action.error != nil {
                    FailureLine(text: L10n.Shell.intervalsLinkFailed)
                }
            }
        }
        .borealText(.body)
        .settingsRow()
    }
}

extension String {
    /// The text without the spaces and line breaks around it.
    fileprivate var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
