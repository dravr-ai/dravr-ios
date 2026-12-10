// ABOUTME: Hears a tapped notification and hands it to the app model as a NotificationTap: category, choice, routing fields.
// ABOUTME: Also lets a notification show while the app is open, as a banner, since the app does not draw it itself.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import UserNotifications

/// The notification center's delegate. The system declares its methods with completion handlers
/// and an async form of each; this implements the async form and does no more than read the
/// response into a ``NotificationTap`` and pass it on.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    private let handle: (NotificationTap) async -> Void

    /// Creates the responder; `handle` carries out what the person tapped.
    init(handle: @escaping (NotificationTap) async -> Void) {
        self.handle = handle
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let content = response.notification.request.content
        let choice: NotificationTap.Choice =
            switch response.actionIdentifier {
            case UNNotificationDefaultActionIdentifier: .open
            case UNNotificationDismissActionIdentifier: .dismiss
            default: .button(response.actionIdentifier)
            }
        await handle(
            NotificationTap(
                category: content.categoryIdentifier, choice: choice, routing: PushRouting(userInfo: content.userInfo)))
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
