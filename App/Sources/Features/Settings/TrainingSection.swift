// ABOUTME: A coach's « Je m'entraîne aussi » in Settings, and the health check it leaves to answer.
// ABOUTME: The server decides what the answer changes; turning it on opens the health check when none was completed.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// Whether a coach trains too. Shown only to an account that coaches: the server refuses the
/// setting to anyone else.
struct TrainingSection: View {
    let profile: ProfileModel
    let status: OnboardingStatus
    /// Says the server stored an answer, whether or not this screen is still open.
    let onStored: () -> Void
    /// Opens the health check.
    let openHealthCheck: () -> Void
    /// The value asked for while its write is in flight; the switch shows it until the server answers.
    @State private var requested: Bool?
    /// Whether the last write of ``profile`` was this switch's, so another row's failure is not said here.
    @State private var hasWritten = false

    var body: some View {
        Section {
            let words = SwitchLabel(label: L10n.Companion.Settings.trains, hint: L10n.Companion.Settings.trainsHint)
            StackedControl {
                Toggle(isOn: trains) { words }
            } words: {
                words
            }
            .environment(\.isEnabled, requested == nil && !profile.saving.isSaving)
            if hasWritten, let error = profile.saving.error {
                FailureLine(text: SettingsWording.failure(error, otherwise: L10n.Errors.generic))
            }
            if status.owesHealthCheck {
                Button(action: openHealthCheck) {
                    SymbolRowLabel(String(localized: L10n.Onboarding.parqHeading), symbol: "heart.text.square")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var trains: Binding<Bool> {
        Binding(
            get: { requested ?? status.servesTraining },
            set: { value in
                requested = value
                hasWritten = true
                Task {
                    let stored = await profile.setTrains(value)
                    requested = nil
                    guard stored else {
                        return
                    }
                    onStored()
                    if profile.onboarding.value?.owesHealthCheck == true {
                        openHealthCheck()
                    }
                }
            })
    }
}
