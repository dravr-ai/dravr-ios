// ABOUTME: Root of the app's view hierarchy: the wordmark when the build is usable, an explanation when it is not.
// ABOUTME: Composes small views and holds no logic beyond choosing between them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import SwiftUI

struct RootView: View {
    let launchState: LaunchState

    var body: some View {
        switch launchState {
        case .ready:
            WordmarkView()
        case .misconfigured:
            MisconfiguredView()
        }
    }
}

/// Shown when the build's server configuration is invalid. The technical reason is in the log.
struct MisconfiguredView: View {
    var body: some View {
        ContentUnavailableView {
            Label("launch.misconfigured.title", systemImage: "exclamationmark.triangle")
        } description: {
            Text("launch.misconfigured.message")
        }
    }
}

#Preview("Root, as this build is configured") {
    RootView(launchState: AppLaunch.resolve(from: Bundle.main))
}

#Preview("Root, misconfigured") {
    RootView(launchState: .misconfigured(.missingValue(.environment)))
}

#Preview("Misconfigured") {
    MisconfiguredView()
}
