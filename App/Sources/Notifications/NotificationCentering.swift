// ABOUTME: The boundary to the system's notification center: its delegate and categories, the person's permission, a notice.
// ABOUTME: The live conformance is UNUserNotificationCenter; the app model receives one, so nothing else reaches the singleton.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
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

    /// Whether the person lets the app show alerts now: what the server is told with the device.
    func alertsAllowed() async -> Bool

    /// Shows `body` as a notification of the app's own, at once: what a lock-screen action that
    /// could not be carried out tells the person.
    func notify(_ body: String) async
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

    func alertsAllowed() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return settings.alertSetting == .enabled
        case .denied, .notDetermined:
            return false
        @unknown default:
            return false
        }
    }

    func notify(_ body: String) async {
        let content = UNMutableNotificationContent()
        content.body = body
        // No trigger: shown now. A fresh id per notice, so two notices never replace each other.
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            Log.logger(.notifications).error(
                "notice not shown: \(error.localizedDescription, privacy: .private)")
        }
    }
}
