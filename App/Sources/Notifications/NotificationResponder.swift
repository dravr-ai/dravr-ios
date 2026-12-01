// ABOUTME: Hears a tapped notification action and hands its category and action ids to the app model.
// ABOUTME: Also lets a notification show while the app is open, as a banner, since the app does not draw it itself.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import UserNotifications

/// The notification center's delegate. The system declares its methods with completion handlers
/// and an async form of each; this implements the async form and does no more than pass the ids on.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    private let handle: (_ category: String, _ action: String) async -> Void

    /// Creates the responder; `handle` carries out an action the person tapped.
    init(handle: @escaping (_ category: String, _ action: String) async -> Void) {
        self.handle = handle
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        await handle(response.notification.request.content.categoryIdentifier, response.actionIdentifier)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
