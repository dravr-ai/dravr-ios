// ABOUTME: Where Dravr reaches the person: this app, their chat apps or both, for someone with a chat app linked.
// ABOUTME: The choice is written at once; one that reaches this app asks the system for its notification permission.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The notification door's choices, with what the one in force does under them.
///
/// Nothing shows until the door has loaded, nor for a person with no chat app linked: this app is
/// then the only door.
struct NotificationDoorSection: View {
    let model: NotificationDoorModel
    @Environment(AppModel.self) private var app

    var body: some View {
        if let current = model.door.value {
            if current.offersChoice {
                section(current)
            }
        } else if let error = model.door.error {
            Section {
                LoadFailedRow(text: SettingsWording.failure(error, otherwise: L10n.Errors.unknown)) {
                    await model.load()
                }
            }
        }
    }

    private func section(_ current: PersonalNotificationDoor) -> some View {
        Section {
            Picker(selection: selection(current)) {
                ForEach(current.choices, id: \.self) { door in
                    if let name = SettingsWording.name(of: door) {
                        Text(name).borealText(.body).tag(door)
                    }
                }
            } label: {
                Text(L10n.Companion.NotificationDoor.title)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .environment(\.isEnabled, !model.saving.isSaving)
        } header: {
            SectionHeader(String(localized: L10n.Companion.NotificationDoor.title))
        } footer: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                if let hint = SettingsWording.hint(of: current.door) {
                    SettingsFooter(hint)
                }
                if model.saving.error != nil {
                    FailureLine(text: L10n.Companion.NotificationDoor.saveFailed)
                }
            }
        }
        .settingsRow()
    }

    private func selection(_ current: PersonalNotificationDoor) -> Binding<NotificationDoor> {
        Binding {
            current.door
        } set: { choice in
            Task {
                if await model.choose(choice), choice.reachesApp {
                    _ = await app.notifications.requestAuthorization()
                    // The server pushes only to a device that allows alerts: tell it the answer.
                    app.registerForPush()
                }
            }
        }
    }
}
