// ABOUTME: The app delegate SwiftUI keeps for the one callback with no SwiftUI form: the APNs device token.
// ABOUTME: Hands the token to the app model, holding it until the model is attached; logs a refusal, never a token.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import OSLog
import UIKit

/// Receives the device token the system issues after ``RemoteNotificationRegistering/register()``.
///
/// SwiftUI makes the delegate itself (`@UIApplicationDelegateAdaptor`), so the model is attached
/// once the scene is up; a token that arrives before that waits here for it.
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    private var model: AppModel?
    private var waitingToken: Data?

    /// Hands every token to `model` from now on, starting with one that already arrived.
    func attach(_ model: AppModel) {
        self.model = model
        if let token = waitingToken {
            waitingToken = nil
            model.receivePushToken(token)
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        guard let model else {
            waitingToken = deviceToken
            return
        }
        model.receivePushToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        // A build without the aps-environment entitlement (the unsigned gate build) lands here.
        Log.logger(.notifications).notice(
            "APNs registration refused: \(error.localizedDescription, privacy: .public)")
    }
}
