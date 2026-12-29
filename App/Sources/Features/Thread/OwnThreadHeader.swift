// ABOUTME: The header of the reader's own thread: Dravr, the agent that leads it under the name, and a tap to change it.
// ABOUTME: Plain while the server names no agent; the tap sends the message the server answers with its agent card.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The title of the reader's own thread.
struct OwnThreadHeader: View {
    let store: ThreadStore
    /// The thread's name: the product's.
    let name: String
    /// The line under it, which names the agent that leads the thread; `nil` while none is known.
    let subtitle: String?
    /// Whether the thread takes messages here; false for one an outside app owns.
    let takesMessages: Bool
    /// Sends a tapped control's value, showing its label.
    let postback: (_ value: String, _ label: String) -> Void

    var body: some View {
        if let subtitle {
            RoomTitleButton(
                name: name, subtitle: subtitle, avatar: .mark, hint: ThreadWording.changeAgent, isActive: canAsk
            ) {
                postback(ThreadLead.changeRequest, ThreadWording.changeAgent)
            }
        } else {
            RoomTitle(name: name, avatar: .mark)
        }
    }

    /// Whether a tap may send: the thread has been read, and no reply is being written in it,
    /// streamed here or awaited from the server.
    private var canAsk: Bool {
        takesMessages && store.loadState == .loaded && store.reply == nil && store.awaitingSince == nil
    }
}
