// ABOUTME: When the agent writes first: the check-in cadence and, for someone who coaches, the morning brief.
// ABOUTME: Each choice is written at once and the screen shows what the server stored, never what was tapped.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The check-in cadence: four choices, the hour the server sends at, and why a write failed.
struct CheckInScreen: View {
    let model: CheckInModel
    @Environment(AppModel.self) private var app

    var body: some View {
        Form {
            if let preference = model.checkIn.value {
                Section {
                    Picker(selection: selection(preference)) {
                        ForEach(CheckInChoice.options, id: \.self) { cadence in
                            if let name = SettingsWording.name(of: cadence) {
                                Text(name).borealText(.body).tag(cadence)
                            }
                        }
                    } label: {
                        Text(L10n.Settings.selectCheckIn)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .settingsRow()
                } header: {
                    SectionHeader(String(localized: L10n.Settings.selectCheckIn))
                } footer: {
                    footer(preference)
                }
                if CheckInChoice.hour(of: preference) != nil {
                    Section {
                        StackedControl {
                            Picker(selection: hour(preference)) {
                                ForEach(Array(CheckInPreference.hours), id: \.self) { hour in
                                    Text(verbatim: SettingsWording.timeOfDay(DateComponents(hour: hour, minute: 0)))
                                        .tag(hour)
                                }
                            } label: {
                                HourLabel()
                            }
                            .pickerStyle(.menu)
                        } words: {
                            HourLabel()
                        }
                    }
                    .settingsRow()
                }
            } else if let error = model.checkIn.error {
                LoadFailedRow(text: SettingsWording.failure(error, otherwise: L10n.Errors.unknown)) {
                    await model.load()
                }
            } else {
                LoadingRow()
            }
        }
        .settingsForm()
        .navigationTitle(Text(L10n.Settings.checkIn))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.load() }
        .environment(\.isEnabled, !model.saving.isSaving)
    }

    private func selection(_ preference: CheckInPreference) -> Binding<CheckInCadence> {
        Binding {
            CheckInChoice.selected(preference)
        } set: { cadence in
            Task {
                // A check-in that runs reaches the person as a notification: the system asks for
                // its permission once, when they turn one on.
                if await model.setCadence(cadence), cadence != .off {
                    _ = await app.notifications.requestAuthorization()
                    // The server pushes only to a device that allows alerts: tell it the answer.
                    app.registerForPush()
                }
            }
        }
    }

    private func hour(_ preference: CheckInPreference) -> Binding<Int> {
        Binding {
            preference.localHour
        } set: { hour in
            Task { await model.setHour(hour) }
        }
    }

    @ViewBuilder private func footer(_ preference: CheckInPreference) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SettingsFooter(L10n.Settings.checkInDescription)
            if let hint = SettingsWording.hint(for: preference) {
                SettingsFooter(hint)
            }
            if model.saving.error != nil {
                FailureLine(text: L10n.Settings.checkInSaveFailed)
            }
        }
    }
}

/// The coach's morning brief: whether it posts, at which hour, and how its last run ended.
struct BriefScreen: View {
    let model: CoachBriefModel

    var body: some View {
        Form {
            if let brief = model.brief.value {
                Section {
                    Toggle(isOn: active(brief)) {
                        Text(L10n.Routines.Settings.Name.morningBrief).borealText(.body)
                    }
                    StackedControl {
                        Picker(selection: hour(brief)) {
                            ForEach(Array(CoachBrief.hours), id: \.self) { hour in
                                Text(verbatim: SettingsWording.timeOfDay(DateComponents(hour: hour, minute: 0)))
                                    .tag(hour)
                            }
                        } label: {
                            HourLabel()
                        }
                        .pickerStyle(.menu)
                    } words: {
                        HourLabel()
                    }
                } header: {
                    SectionHeader(String(localized: L10n.Routines.Settings.Name.morningBrief))
                } footer: {
                    footer(brief)
                }
                .settingsRow()
            } else if let error = model.brief.error {
                LoadFailedRow(text: SettingsWording.failure(error, otherwise: L10n.Errors.unknown)) {
                    await model.load()
                }
            } else {
                LoadingRow()
            }
        }
        .settingsForm()
        .navigationTitle(Text(L10n.Routines.Settings.Name.morningBrief))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.load() }
        .environment(\.isEnabled, !model.saving.isSaving)
    }

    private func active(_ brief: CoachBrief) -> Binding<Bool> {
        Binding {
            brief.isActive
        } set: { isOn in
            Task { await model.apply(CoachBriefChange(paused: !isOn)) }
        }
    }

    private func hour(_ brief: CoachBrief) -> Binding<Int> {
        Binding {
            brief.hour
        } set: { hour in
            Task { await model.apply(CoachBriefChange(hour: hour)) }
        }
    }

    @ViewBuilder private func footer(_ brief: CoachBrief) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SettingsFooter(L10n.Routines.Settings.About.morningBrief)
            if let lastRun = SettingsWording.lastRun(of: brief) {
                SettingsFooter(lastRun)
            }
            if model.saving.error != nil {
                FailureLine(text: L10n.Routines.Settings.saveFailed)
            }
        }
    }
}

/// The words of an hour menu, whole at every text size.
private struct HourLabel: View {
    var body: some View {
        Text(L10n.Routines.Settings.Editor.hourLabel)
            .borealText(.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A row that says a read is under way.
struct LoadingRow: View {
    var body: some View {
        LoadingState(String(localized: L10n.Common.loading))
            .listRowBackground(Color.clear)
    }
}

/// A row that says a read failed, with the way to read again.
struct LoadFailedRow: View {
    let text: LocalizedStringResource
    let retry: () async -> Void

    var body: some View {
        ContentState(.failure, symbol: "exclamationmark.triangle", title: String(localized: text)) {
            Button(String(localized: L10n.Common.retry)) {
                Task { await retry() }
            }
        }
        .listRowBackground(Color.clear)
    }
}
