// ABOUTME: The plan button at the trailing edge of a person's own thread, which opens Today and the week.
// ABOUTME: Its own view because the athlete's shell and the coach's page « Moi » both carry it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
import SwiftUI

/// The plan button.
struct PlanButton: View {
    /// Opens Today and the week.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "calendar")
        }
        .accessibilityLabel(Text(L10n.Companion.Thread.openPlan))
    }
}

#Preview("Plan button") {
    NavigationStack {
        Text(verbatim: "Thread")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { PlanButton {} } }
    }
}
