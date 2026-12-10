// ABOUTME: Entry point of the Dravr iOS app: resolves the build configuration and shows the root scene.
// ABOUTME: Stays thin on purpose; product behaviour lives in the packages under Packages/. Keeps the push delegate.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrFoundation
import SwiftUI

@main
struct DravrApp: App {
    /// The delegate of the one callback SwiftUI has no form for: the APNs device token.
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate
    private let launchState: LaunchState
    /// The wiring over the configured server; `nil` when the build is misconfigured.
    private let model: AppModel?

    /// Registers the bundled faces for this process, before the first view draws, and wires the
    /// session when the build's configuration is usable.
    init() {
        BorealFonts.registerAtLaunch(reportingTo: Log.logger(.design))
        let launchState = AppLaunch.resolve(from: Bundle.main)
        self.launchState = launchState
        if case .ready(let configuration, let apns, let bundleID) = launchState {
            let model = AppModel.live(
                configuration: configuration, apns: apns, bundleID: bundleID, bundle: Bundle.main)
            // Before the first scene: a tapped notification action is delivered as soon as the
            // app is up, and the delegate must exist by then.
            model.activateNotifications()
            self.model = model
        } else {
            model = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(launchState: launchState, model: model)
                // The accent of every system control is the generated primary token.
                .tint(BorealTokens.Colors.primary)
                .task {
                    if let model {
                        pushDelegate.attach(model)
                    }
                }
        }
    }
}
