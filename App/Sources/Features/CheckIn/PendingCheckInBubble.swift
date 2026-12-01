// ABOUTME: The answer that has not reached the server: the reader's bubble with the dashed outline and why it is waiting.
// ABOUTME: It goes by itself when the network is back, and the line says so; it is drawn until the server holds the card.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The pending answer as the thread shows it.
struct PendingCheckInBubble: View {
    let pending: PendingCheckIn

    var body: some View {
        MessageBubble(
            CheckInWording.bubble(pending.answer),
            sender: .own(spokenName: String(localized: L10n.Companion.Thread.you)),
            footnote: String(localized: L10n.Companion.Thread.queuedOffline),
            isEmphasised: true, delivery: .pending
        )
        // Sized to its whole text: at the largest text sizes the row was cut to one line, which
        // dropped the pain, the part that alerts the coach.
        .fixedSize(horizontal: false, vertical: true)
    }
}
