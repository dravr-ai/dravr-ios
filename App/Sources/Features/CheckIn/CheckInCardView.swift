// ABOUTME: The check-in answer in the thread: the reader's bubble with the answer's words, and « Modifier » for fifteen minutes.
// ABOUTME: The window closes by itself: the view is redrawn at the instant the server says the answer stops being editable.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// What « Modifier » does: opens the check-in sheet on the answer being changed. The shell sets it.
struct EditCheckInAction {
    private let run: () -> Void

    init(_ run: @escaping () -> Void = {}) {
        self.run = run
    }

    func callAsFunction() {
        run()
    }
}

extension EnvironmentValues {
    @Entry var editCheckIn = EditCheckInAction()
}

/// The card an answer posted, and the way to change it while the server allows.
struct CheckInCardView: View {
    let message: ChatMessage
    let card: CheckInCard
    let name: String
    let time: String
    @Environment(\.editCheckIn) private var edit
    @State private var isEditable: Bool

    init(message: ChatMessage, card: CheckInCard, name: String, time: String) {
        self.message = message
        self.card = card
        self.name = name
        self.time = time
        _isEditable = State(initialValue: card.isEditable(at: .now))
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            MessageBubble(message.content, sender: .own(spokenName: name), time: time, isEmphasised: true)
            if isEditable {
                Button {
                    edit()
                } label: {
                    Text(L10n.Companion.CheckIn.edit)
                        .borealText(.subheadline)
                        .fontWeight(BorealTokens.Weight.semibold)
                        .frame(
                            minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget)
                }
                .accessibilityLabel(Text(L10n.Companion.CheckIn.editLabel))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        // The window closes by itself, at the instant the server says the answer stops being
        // editable: the button goes then, with nothing to refresh.
        .task(id: card.editableUntil) {
            isEditable = card.isEditable(at: .now)
            let remaining = card.editableUntil.timeIntervalSinceNow
            guard remaining > 0 else {
                return
            }
            // A cancelled sleep means the row left the screen: the window is read again when it
            // comes back, so the cancellation needs no handling.
            try? await Task.sleep(for: .seconds(remaining))
            isEditable = false
        }
    }
}
