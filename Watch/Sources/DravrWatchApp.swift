// ABOUTME: Entry point of the Dravr watchOS app: shows the wordmark.
// ABOUTME: Stays thin on purpose; product behaviour lives in the packages under Packages/.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI

@main
struct DravrWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchWordmarkView()
        }
    }
}

struct WatchWordmarkView: View {
    var body: some View {
        Text("brand.name")
            .font(.title2.weight(.semibold))
            .foregroundStyle(.tint)
            .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    WatchWordmarkView()
}
