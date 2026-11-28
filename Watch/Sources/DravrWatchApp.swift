// ABOUTME: Entry point of the Dravr watchOS app: shows the wordmark.
// ABOUTME: Stays thin on purpose; product behaviour lives in the packages under Packages/.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrFoundation
import SwiftUI

@main
struct DravrWatchApp: App {
    /// The watch app is its own process on another device: it registers the bundled faces itself.
    init() {
        BorealFonts.registerAtLaunch(reportingTo: Log.logger(.design))
    }

    var body: some Scene {
        WindowGroup {
            WatchWordmarkView()
                // The accent of every system control is the generated primary token.
                .tint(BorealTokens.Colors.primary)
        }
    }
}

struct WatchWordmarkView: View {
    var body: some View {
        Text("brand.name")
            .borealWordmark(.title2)
            .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    WatchWordmarkView()
}
