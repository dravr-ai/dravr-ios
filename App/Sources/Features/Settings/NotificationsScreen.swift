// ABOUTME: What reaches the person and where: the door, then per category on or off and quiet hours in the device's zone.
// ABOUTME: Every change writes the category's whole row, built on the row the server returned, never on a default.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The notification door and categories.
struct NotificationsScreen: View {
    @State private var model: NotificationPreferencesModel
    @State private var door: NotificationDoorModel

    init(app: AppModel) {
        _model = State(initialValue: app.makeNotificationPreferencesModel())
        _door = State(initialValue: app.makeNotificationDoorModel())
    }

    var body: some View {
        Form {
            if let preferences = model.preferences.value {
                Section {
                    Text(L10n.NotifPrefs.intro)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .listRowBackground(Color.clear)
                    if model.saving.error != nil {
                        FailureLine(text: L10n.Settings.changesFailed)
                            .listRowBackground(Color.clear)
                    }
                }
                NotificationDoorSection(model: door)
                ForEach(NotificationCategory.all, id: \.self) { category in
                    if let name = SettingsWording.name(of: category) {
                        CategorySection(preference: preferences.preference(for: category), name: name) { changed in
                            Task { await model.save(changed) }
                        }
                    }
                }
            } else if model.preferences.error != nil {
                LoadFailedRow(text: L10n.NotifPrefs.loadFailedMobile) {
                    await model.load()
                }
            } else {
                LoadingState(String(localized: L10n.NotifPrefs.loading))
                    .listRowBackground(Color.clear)
            }
        }
        .settingsForm()
        .navigationTitle(Text(L10n.NotifPrefs.title))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        async let categories: Void = model.load()
        async let reach: Void = door.load()
        _ = await (categories, reach)
    }
}

/// One category: its switch, its line, and its quiet hours while it notifies.
private struct CategorySection: View {
    let preference: NotificationPreference
    /// The category's name, which the section's header and its switch carry.
    let name: LocalizedStringResource
    let save: (NotificationPreference) -> Void
    /// The window the time pickers show while the person turns them, written once they stop.
    @State private var pendingWindow: QuietWindow?

    /// How long the pickers rest before the window they show is written: a wheel passes through
    /// many times on its way to the one the person wants.
    private static let settleDelay = Duration.milliseconds(800)

    var body: some View {
        Section {
            Toggle(isOn: enabled) {
                Text(L10n.NotifPrefs.categoryNotifications(category: String(localized: name))).borealText(.body)
            }
            if preference.enabled {
                Toggle(isOn: quiet) {
                    Text(L10n.NotifPrefs.quietHoursAndLimit).borealText(.body)
                }
                if let window = shownWindow {
                    DatePicker(selection: end(of: window, setting: \.start), displayedComponents: .hourAndMinute) {
                        Text(L10n.NotifPrefs.quietFrom).borealText(.body)
                    }
                    DatePicker(selection: end(of: window, setting: \.end), displayedComponents: .hourAndMinute) {
                        Text(L10n.NotifPrefs.quietUntil).borealText(.body)
                    }
                }
            }
        } header: {
            SectionHeader(String(localized: name))
        } footer: {
            Text(SettingsWording.blurb(of: preference.category))
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
        .settingsRow()
        .task(id: pendingWindow) {
            guard let pendingWindow else {
                return
            }
            do {
                try await Task.sleep(for: Self.settleDelay)
            } catch {
                return  // A newer turn of the wheel replaced this one.
            }
            save(
                QuietHours.setting(
                    preference, start: pendingWindow.start, end: pendingWindow.end,
                    timezone: TimeZone.current.identifier))
        }
        .onChange(of: preference) { pendingWindow = nil }
    }

    /// The window on screen: the one being turned, else the stored one.
    private var shownWindow: QuietWindow? {
        pendingWindow ?? QuietHours.window(of: preference).map { QuietWindow(start: $0.start, end: $0.end) }
    }

    private var enabled: Binding<Bool> {
        Binding {
            preference.enabled
        } set: { isOn in
            var changed = preference
            changed.enabled = isOn
            save(changed)
        }
    }

    private var quiet: Binding<Bool> {
        Binding {
            QuietHours.window(of: preference) != nil
        } set: { isOn in
            save(
                QuietHours.setting(
                    preference, start: isOn ? QuietHours.defaultStart : nil, end: isOn ? QuietHours.defaultEnd : nil,
                    timezone: TimeZone.current.identifier))
        }
    }

    /// One end of the window as a date today, so the system's time picker can edit it.
    private func end(of window: QuietWindow, setting side: WritableKeyPath<QuietWindow, TimeOfDay>) -> Binding<Date> {
        Binding {
            Self.date(of: window[keyPath: side])
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            guard let hour = parts.hour, let minute = parts.minute, let time = TimeOfDay(hour: hour, minute: minute)
            else {
                return
            }
            var changed = window
            changed[keyPath: side] = time
            pendingWindow = changed
        }
    }

    private static func date(of time: TimeOfDay) -> Date {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: DateComponents(hour: time.hour, minute: time.minute), to: midnight) ?? midnight
    }
}

/// A quiet-hours window whose two ends a key path can name.
private struct QuietWindow: Equatable {
    var start: TimeOfDay
    var end: TimeOfDay
}
