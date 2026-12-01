// ABOUTME: The reply being written: streamed text and cards so far, the step the agent is on, and how long it has run.
// ABOUTME: Also the reply the server writes after the app reopened mid-turn, which does not stream here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The agent's turn while it is being written.
struct PendingReplyView: View {
    /// What the turn is doing, from the stream open here, or `nil` for a reply awaited from a read.
    let reply: StreamingReply?
    /// Since when the server has been writing a reply that does not stream here.
    let awaitingSince: Date?
    let agentName: String
    let postback: (_ value: String, _ label: String) -> Void

    var body: some View {
        let prose = reply.map { ReplyLayout.streamingProse(text: $0.text, blocks: $0.blocks) } ?? ""
        let trail = TurnTrail(progress: reply?.progress ?? [], hasProse: !prose.isEmpty)
        let status = reply == nil ? awaiting : String(localized: ThreadWording.step(trail.currentKey))
        AgentMessage(
            ReplyProse.attributed(prose), name: agentName, role: String(localized: L10n.Companion.Thread.agentByline),
            phase: .streaming(spokenStatus: status)
        ) {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                // While the words arrive the writing dots say enough; any other step is named.
                if reply == nil || trail.currentKey != TurnTrail.Key.writing {
                    TurnStatusView(status: status, startedAt: reply?.startedAt ?? awaitingSince)
                }
                if let reply {
                    ReplyCardsView(
                        cards: ReplyLayout.streamingCards(text: reply.text, blocks: reply.blocks), postback: postback)
                }
            }
        }
    }

    private var awaiting: String {
        String(localized: L10n.Companion.Thread.awaitingReply(name: agentName))
    }
}

/// The step line of a running turn, with the time it has run once that is worth saying, and the
/// reassurance that the athlete may leave once it runs long.
struct TurnStatusView: View {
    let status: String
    let startedAt: Date?

    /// The elapsed line counts in whole seconds.
    private static let tick: TimeInterval = 1

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.tick)) { context in
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                ProgressNote(status, state: .running)
                if let startedAt, let elapsed = TurnTrail.elapsed(since: startedAt, now: context.date) {
                    Text(ThreadWording.elapsed(elapsed))
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.outline)
                        .monospacedDigit()
                }
                if let startedAt, TurnTrail.isSafeToLeave(since: startedAt, now: context.date) {
                    Text(L10n.Chat.Turn.safeToLeave)
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview("Awaited reply") {
    PendingReplyView(reply: nil, awaitingSince: .now.addingTimeInterval(-50), agentName: "Dravr") { _, _ in }
        .padding()
        .background(BorealTokens.Colors.surface)
}
