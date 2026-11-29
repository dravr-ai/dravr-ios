// ABOUTME: The line over a list or a thread whose last read failed: what went wrong, and a retry.
// ABOUTME: What is already on screen stays; this says it may be out of date until a read succeeds.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrDesign
import DravrStrings
import SwiftUI

/// A failed read after the first one, over the content it left in place.
struct RefreshFailureBar: View {
    let error: APIError
    let retry: () -> Void

    var body: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            StatusLine(String(localized: error.failureMessage), tone: .error)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(String(localized: L10n.Common.retry), action: retry)
                .buttonStyle(BorealPillButtonStyle(.tonal))
        }
        .padding(.horizontal, BorealTokens.Spacing.medium)
        .padding(.vertical, BorealTokens.Spacing.small)
        .background(BorealTokens.Colors.surface)
    }
}

#Preview("Offline") {
    RefreshFailureBar(error: .transport(.offline)) {}
}

#Preview("Server refused") {
    RefreshFailureBar(error: .unexpectedStatus(status: 502, requestID: nil, retryAfter: nil)) {}
}
