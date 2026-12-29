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
    /// How the thread names its agent: as the product in the reader's own thread, else by its title.
    let naming: AgentNaming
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
                    ownWords, sender: .own(spokenName: you), time: time, footnote: ownState?.footnote ?? via,
                    delivery: ownState?.delivery ?? .sent)
            }
        case .agent:
            AgentMessage(
                prose, name: replyAgent, role: naming.showsRole ? agentRole : nil,
                time: time, showsByline: entry.startsRun, reveal: specialist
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

    /// The reader's own words; in their own thread, a tap of its header reads as its label.
    private var ownWords: String {
        let content = entry.row.message.content
        return naming.showsRole ? content : ThreadWording.ownWords(content)
    }

    /// The name heading this reply: the product's in the reader's own thread; elsewhere the agent
    /// its row names, else the thread's.
    private var replyAgent: String {
        naming.signature(answeredByTitle: entry.row.message.answeredByTitle)
    }

    /// Which specialist wrote a reply signed with the product's name, told on a tap of its byline.
    private var specialist: SpecialistReveal? {
        naming.specialist(answeredByTitle: entry.row.message.answeredByTitle).map { title in
            SpecialistReveal(
                sentence: String(localized: L10n.Companion.Thread.answeredBy(name: title)),
                actionName: String(localized: L10n.Companion.Thread.whoAnswered))
        }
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
                createdAt: .now, answeredBy: "agent-1", answeredByTitle: "Ultra-Trail Agent")),
    ]
    let own = ThreadAddress(
        conversationID: "preview", groupID: nil, title: "Ultra-Trail Agent", agentTitle: "Ultra-Trail Agent",
        isPersonal: true, isOutsideApp: false)
    let naming = AgentNaming(address: own, groupAgentTitle: nil, productName: "Dravr")
    ScrollView {
        VStack(spacing: BorealTokens.Spacing.mdMinus) {
            ForEach(ThreadTimeline.items(for: rows, calendar: .current, now: .now)) { item in
                if case .entry(let entry) = item {
                    ThreadEntryView(entry: entry, naming: naming, cards: [], ownState: nil) { _, _ in }
                }
            }
        }
        .padding()
    }
    .background(BorealTokens.Colors.surface)
}
