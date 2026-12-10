// ABOUTME: The boundary to APNs registration: ask the system for this install's token, and read the install's id.
// ABOUTME: The live conformance is UIApplication and UIDevice; the token arrives at PushAppDelegate.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import UIKit

/// What the app asks of the system to be pushed to.
protocol RemoteNotificationRegistering {
    /// Asks the system for this install's device token. It is issued whether or not the person
    /// allows alerts, asks them nothing, and arrives at the app delegate's callback.
    func register()

    /// This install's id for the server's device row (`identifierForVendor`), `nil` until the
    /// device has been unlocked after a restart.
    func installationID() -> String?
}

/// The system's own registration.
struct SystemRemoteNotifications: RemoteNotificationRegistering {
    func register() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    func installationID() -> String? {
        UIDevice.current.identifierForVendor?.uuidString
    }
}
