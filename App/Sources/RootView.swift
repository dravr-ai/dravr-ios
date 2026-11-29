// ABOUTME: Root of the app's view hierarchy: the session's screens when the build is usable, an explanation when it is not.
// ABOUTME: Composes small views and holds no logic beyond choosing between them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import SwiftUI

struct RootView: View {
    let launchState: LaunchState
    /// The wiring over the configured server; `nil` only for a misconfigured build.
    let model: AppModel?

    var body: some View {
        if case .ready = launchState, let model {
            SessionRootView()
                .environment(model)
        } else {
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

#Preview("Root, misconfigured") {
    RootView(launchState: .misconfigured(.missingValue(.environment)), model: nil)
}

#Preview("Misconfigured") {
    MisconfiguredView()
}
