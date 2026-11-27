// ABOUTME: Entry point of the Dravr iOS app: resolves the build configuration and shows the root scene.
// ABOUTME: Stays thin on purpose; product behaviour lives in the packages under Packages/.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI

@main
struct DravrApp: App {
    private let launchState = AppLaunch.resolve(from: Bundle.main)

    var body: some Scene {
        WindowGroup {
            RootView(launchState: launchState)
        }
    }
}
