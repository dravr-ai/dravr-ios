// ABOUTME: One row of a group room shown from its transcript: a member's bubble, the agent's reply, a correction or a placeholder.
// ABOUTME: ThreadTimeline gives the row its RoomVoice and run; this view words it and hangs the agent's cards under its reply.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// A row the room shows: words another member, the agent or the human coach put in the room.
struct RoomUtterance: View {
    let row: ThreadRow
    /// How the row is drawn, from ``ThreadTimeline``, which read it with the group's human coach.
    let voice: RoomVoice
    /// The name the room's agent goes by.
    let agentName: String
    /// The row's words as prose, for an agent's reply: the thread parses the server's Markdown.
    let prose: AttributedString
    /// When the row was written, already formatted.
    let time: String
    /// Whether the row opens a run and so carries its author's name and avatar.
    let startsRun: Bool
    /// The cards hung under an agent's reply.
    let cards: [ReplyBlock]
    let postback: (_ value: String, _ label: String) -> Void

    var body: some View {
        switch voice {
        case .ownWords:
            MessageBubble(
                row.message.content, sender: .own(spokenName: String(localized: L10n.Companion.Thread.you)), time: time)
        case .memberWords(let name, let isHumanCoach):
            MessageBubble(
                row.message.content,
                sender: .other(
                    name: name, role: isHumanCoach ? String(localized: L10n.HumanCoach.threadByline) : nil,
                    initials: String(RoomInitials.of(name ?? "").prefix(1))),
                time: time, showsSender: startsRun)
        case .agentReplyToReader:
            agentReply(role: agentByline)
        case .agentReply(answering: let member):
            agentReply(role: member.map { String(localized: L10n.Chat.roomReplyTo(name: $0)) } ?? agentByline)
        case .correction(let coach, let member, let ofReader, let excerpt):
            let quoted = excerpt.map { [String(localized: L10n.Chat.roomCorrectionOf(excerpt: $0))] } ?? []
            SystemNote(
                lines: [row.message.content] + quoted,
                heading: Self.correctionHeading(coach: coach, member: member, ofReader: ofReader)
                    .map { String(localized: $0) },
                symbol: "checkmark.bubble")
        case .withheldWords:
            SystemNote(lines: [String(localized: L10n.Chat.roomEntryHidden)], symbol: "eye.slash")
        case .withheldReply:
            SystemNote(lines: [String(localized: L10n.Chat.roomReplyHidden)], symbol: "eye.slash")
        }
    }

    private func agentReply(role: String) -> some View {
        AgentMessage(prose, name: agentName, role: role, time: time, showsByline: startsRun) {
            ReplyCardsView(cards: cards, postback: postback)
        }
    }

    private var agentByline: String {
        String(localized: L10n.Companion.Thread.agentByline)
    }

    /// Whose correction it is and whose reply it corrects, worded; `nil` when the transcript does
    /// not name the member whose reply it corrects.
    private static func correctionHeading(coach: String?, member: String?, ofReader: Bool) -> LocalizedStringResource? {
        switch CorrectionHeading.of(coach: coach, member: member, ofReader: ofReader) {
        case .ownNamed(let coach): L10n.Chat.roomCorrectionOwnNamed(coach: coach)
        case .own: L10n.Chat.roomCorrectionOwn
        case .toNamed(let coach, let member): L10n.Chat.roomCorrectionToNamed(coach: coach, name: member)
        case .toMember(let member): L10n.Chat.roomCorrectionTo(name: member)
        case nil: nil
        }
    }
}

#if DEBUG
    /// The sample room rows, each in the voice its entry speaks in.
    private struct RoomUtterancePreview: View {
        let rows: [ThreadRow]

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.mdMinus) {
                    ForEach(rows) { row in
                        if let room = row.room {
                            // A sample that is not valid Markdown previews as its plain text.
                            RoomUtterance(
                                row: row, voice: RoomVoice.of(room, humanCoachID: RoomPreviewSamples.coachID),
                                agentName: "Tri — longue distance Agent",
                                prose: (try? AttributedString(markdown: row.message.content))
                                    ?? AttributedString(row.message.content),
                                time: row.message.createdAt.formatted(date: .omitted, time: .shortened),
                                startsRun: true, cards: []
                            ) { _, _ in }
                        }
                    }
                }
                .padding()
            }
            .background(BorealTokens.Colors.surface)
        }
    }

    #Preview("Room lines") {
        RoomUtterancePreview(rows: RoomPreviewSamples.roomRows)
    }

    #Preview("Member words") {
        RoomUtterancePreview(rows: Array(RoomPreviewSamples.roomRows.prefix(1)))
    }

    #Preview("The coach's line") {
        RoomUtterancePreview(rows: Array(RoomPreviewSamples.roomRows.dropFirst(1).prefix(1)))
    }

    #Preview("Agent reply to a member") {
        RoomUtterancePreview(rows: Array(RoomPreviewSamples.roomRows.dropFirst(2).prefix(1)))
    }

    #Preview("Correction") {
        RoomUtterancePreview(rows: Array(RoomPreviewSamples.roomRows.dropFirst(3).prefix(1)))
    }

    #Preview("Withheld") {
        RoomUtterancePreview(rows: Array(RoomPreviewSamples.roomRows.suffix(1)))
    }
#endif
