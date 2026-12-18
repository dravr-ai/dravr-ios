// ABOUTME: The answer that has not reached the server: the reader's bubble with the dashed outline and why it is waiting.
// ABOUTME: It goes by itself when the network is back, and the line says so, and that the coach is told then when it alerts.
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
    @Environment(\.checkInCoach) private var coach
    @Environment(CheckInStore.self) private var checkIn: CheckInStore?

    var body: some View {
        MessageBubble(
            CheckInWording.bubble(pending.answer),
            sender: .own(spokenName: String(localized: L10n.Companion.Thread.you)),
            footnote: footnote,
            isEmphasised: true, delivery: .pending
        )
        // Sized to its whole text: at the largest text sizes the row was cut to one line, which
        // dropped the pain, the part that alerts the coach.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Why it waits. An answer that tells the human coach once the server has it says so too: the
    /// sheet promised the coach would hear at once, and until it goes they have not.
    private var footnote: String {
        guard let coach, checkIn?.tellsCoach(pending.answer) == true else {
            return String(localized: L10n.Companion.Thread.queuedOffline)
        }
        return String(localized: L10n.Companion.CheckIn.coachAlertQueued(name: coach))
    }
}
