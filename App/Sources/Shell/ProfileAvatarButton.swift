// ABOUTME: The avatar both signed-in shells put at the leading edge of their roots, which opens profile and settings.
// ABOUTME: One letter, from the person's name else their email, so the athlete's and the coach's shells draw the same one.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrDesign
import DravrStrings
import SwiftUI

/// The avatar button: the first letter of the person's name, else of their email.
struct ProfileAvatarButton: View {
    /// The person's display name; `nil` or empty falls back to `email`.
    let name: String?
    /// The person's email.
    let email: String
    /// What VoiceOver calls the button.
    let label: LocalizedStringResource
    /// Opens profile and settings.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: Initial.of(name.flatMap { $0.isEmpty ? nil : $0 } ?? email))
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
        .accessibilityLabel(Text(label))
    }
}

/// Profile and settings as both shells present them: signing out closes the sheet first.
struct ShellSettingsSheet: View {
    let app: AppModel
    /// The signed-in person's email.
    let email: String
    /// Closes the sheet.
    let dismiss: () -> Void

    var body: some View {
        SettingsScreen(email: email, version: app.version) {
            dismiss()
            Task { await app.session.signOut() }
        }
    }
}

#Preview("Name and email") {
    NavigationStack {
        Text(verbatim: "Home")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileAvatarButton(name: "léa", email: "lea@example.com", label: L10n.Companion.Rooms.openProfile)
                    {}
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ProfileAvatarButton(name: "", email: "tom@example.com", label: L10n.Companion.Coach.openProfile) {}
                }
            }
    }
}
