// ABOUTME: Entry point of the Dravr iOS app: resolves the build configuration and shows the root scene.
// ABOUTME: Stays thin on purpose; product behaviour lives in the packages under Packages/.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrFoundation
import SwiftUI

@main
struct DravrApp: App {
    private let launchState = AppLaunch.resolve(from: Bundle.main)

    /// Registers the bundled faces for this process, before the first view draws.
    init() {
        BorealFonts.registerAtLaunch(reportingTo: Log.logger(.design))
    }

    var body: some Scene {
        WindowGroup {
            RootView(launchState: launchState)
                // The accent of every system control is the generated primary token.
                .tint(BorealTokens.Colors.primary)
        }
    }
}
