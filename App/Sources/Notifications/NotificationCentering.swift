// ABOUTME: The boundary to the system's notification center: its delegate and categories, and the person's permission.
// ABOUTME: The live conformance is UNUserNotificationCenter; the app model receives one, so nothing else reaches the singleton.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import OSLog
import UserNotifications

extension LogCategory {
    /// The system's notification center and what the person tapped on it.
    static let notifications = LogCategory(rawValue: "notifications")
}

/// What the app asks of the system's notification center.
protocol NotificationCentering {
    /// Makes `responder` the one that hears a tapped action, and tells the system which actions
    /// each category carries. Done at launch, before the system delivers what woke the app.
    func activate(responder: NotificationResponder, categories: Set<UNNotificationCategory>)

    /// Asks the person to allow notifications, if they have not been asked; `true` when allowed.
    func requestAuthorization() async -> Bool
}

/// The system's own center.
struct SystemNotificationCenter: NotificationCentering {
    func activate(responder: NotificationResponder, categories: Set<UNNotificationCategory>) {
        let center = UNUserNotificationCenter.current()
        center.delegate = responder
        center.setNotificationCategories(categories)
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Log.logger(.notifications).error(
                "notification permission request failed: \(error.localizedDescription, privacy: .private)")
            return false
        }
    }
}
