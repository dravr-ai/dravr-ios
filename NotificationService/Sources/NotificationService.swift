// ABOUTME: Notification service extension: receives a remote notification before it is shown.
// ABOUTME: Delivers the content unchanged; it is the hook where later work enriches a push.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import UserNotifications

/// Nonisolated because the system creates and calls the extension off the main actor.
nonisolated final class NotificationService: UNNotificationServiceExtension {
    /// `UNNotificationServiceExtension` is a system class whose only form is a completion handler.
    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        contentHandler(request.content)
    }
}
