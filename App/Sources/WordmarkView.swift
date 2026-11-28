// ABOUTME: The Dravr wordmark on the system background, the first screen of the app.
// ABOUTME: It is content, so it carries no glass: only text styles and the asset catalog accent colour.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI

struct WordmarkView: View {
    var body: some View {
        Text("brand.name")
            .font(.largeTitle.weight(.semibold))
            .foregroundStyle(.tint)
            .padding()
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
    }
}

#Preview {
    WordmarkView()
}
