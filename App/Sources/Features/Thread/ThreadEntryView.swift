// ABOUTME: One entry of the thread: the agent's prose with its cards, the reader's bubble, a room's line, a platform note.
// ABOUTME: The entry's speaker and run come from ThreadTimeline; this view picks the DravrDesign component for each.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The state of the reader's own message that has not got its reply.
struct OwnMessageState: Equatable {
    /// The line under the bubble: on its way, or why it failed.
    let footnote: String
    /// Where the message stands: sent while its reply is on its way, failed when it did not get one.
    let delivery: MessageBubble.Delivery
}

/// One entry, drawn by who speaks it.
struct ThreadEntryView: View {
    let entry: ThreadEntry
    let agentName: String
    /// The cards hung under an agent's reply.
    let cards: [ReplyBlock]
    /// Set on the reader's message whose turn is being sent or has failed.
    let ownState: OwnMessageState?
    let postback: (_ value: String, _ label: String) -> Void

    var body: some View {
        let message = entry.row.message
        switch entry.speaker {
        case .own:
            if let card = message.checkIn {
                CheckInCardView(message: message, card: card, name: you, time: time)
            } else {
                MessageBubble(
                    message.content, sender: .own(spokenName: you), time: time, footnote: ownState?.footnote ?? via,
                    delivery: ownState?.delivery ?? .sent)
            }
        case .agent:
            AgentMessage(
                prose, name: replyAgent, role: agentRole,
                time: time, showsByline: entry.startsRun
            ) {
                ReplyCardsView(cards: cards, postback: postback)
            }
        case .room(let voice):
            RoomUtterance(
                row: entry.row, voice: voice, agentName: replyAgent, prose: prose, time: time,
                startsRun: entry.startsRun, cards: cards, postback: postback)
        case .platform:
            SystemNote(lines: [message.content], symbol: "info.circle")
        }
    }

    /// The agent heading this reply: the one its row names, else the thread's.
    private var replyAgent: String {
        ThreadAgent.reply(answeredByTitle: entry.row.message.answeredByTitle, threadTitle: agentName)
    }

    /// The agent's words, Markdown read as the reply's prose with what its cards draw left out.
    private var prose: AttributedString {
        ReplyProse.attributed(ReplyLayout.prose(entry.row.message.content, beside: cards))
    }

    private var time: String {
        entry.row.message.createdAt.formatted(date: .omitted, time: .shortened)
    }

    /// "via Telegram" under the reader's message that came over a messaging channel.
    private var via: String? {
        ThreadWording.channel(entry.row.message.channelType).map {
            String(localized: L10n.Companion.Thread.via(channel: $0))
        }
    }

    private var you: String {
        String(localized: L10n.Companion.Thread.you)
    }

    private var agentRole: String {
        String(localized: L10n.Companion.Thread.agentByline)
    }
}

#Preview("Entries") {
    let rows = [
        ThreadRow(message: ChatMessage(id: "q", role: .user, content: "How was my last run?", createdAt: .now)),
        ThreadRow(
            message: ChatMessage(
                id: "a", role: .assistant, content: "A **solid** 21.91 km.\n- Easy pace\n- 249 m of climbing",
                createdAt: .now)),
    ]
    ScrollView {
        VStack(spacing: BorealTokens.Spacing.mdMinus) {
            ForEach(ThreadTimeline.items(for: rows, calendar: .current, now: .now)) { item in
                if case .entry(let entry) = item {
                    ThreadEntryView(entry: entry, agentName: "Dravr", cards: [], ownState: nil) { _, _ in }
                }
            }
        }
        .padding()
    }
    .background(BorealTokens.Colors.surface)
}
