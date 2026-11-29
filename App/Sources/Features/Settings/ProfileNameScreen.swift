// ABOUTME: The display name, edited in a field and saved through the profile route.
// ABOUTME: The session republishes the user after the save, so every screen that shows the name follows.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The display-name screen.
struct ProfileNameScreen: View {
    let profile: ProfileModel
    @State private var draft: String
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool

    init(profile: ProfileModel, current: String) {
        self.profile = profile
        _draft = State(initialValue: current)
    }

    var body: some View {
        Form {
            Section {
                TextField(text: $draft, prompt: Text(L10n.Profile.displayNamePlaceholder)) {
                    Text(L10n.Profile.displayName)
                }
                .borealText(.body)
                .textContentType(.name)
                .submitLabel(.done)
                .focused($isFocused)
                .onSubmit(save)
                .settingsRow()
            } header: {
                SectionHeader(String(localized: L10n.Profile.displayName))
            } footer: {
                if failed, let error = profile.saving.error {
                    FailureLine(text: SettingsWording.failure(error, otherwise: L10n.Settings.changesFailed))
                }
            }
        }
        .settingsForm()
        .navigationTitle(Text(L10n.Profile.displayName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if profile.saving.isSaving {
                    ProgressView()
                } else {
                    Button(action: save) {
                        Text(L10n.Common.save)
                    }
                    .environment(\.isEnabled, DisplayName.isValid(draft))
                }
            }
        }
        .onAppear { isFocused = true }
    }

    private func save() {
        guard DisplayName.isValid(draft) else {
            return
        }
        Task {
            if await profile.rename(to: DisplayName.normalized(draft)) {
                dismiss()
            } else {
                failed = true
            }
        }
    }
}
