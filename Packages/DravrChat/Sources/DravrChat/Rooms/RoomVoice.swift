// ABOUTME: Who a row shown from a group room speaks as, and so how the thread draws it: a bubble, the agent, a note.
// ABOUTME: A pure reading of the row's room attribution and the group's human coach; the view words each case.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// How a row of the room is drawn.
///
/// The transcript says who an entry is attributed to; this turns that into the one shape the
/// thread draws it in, by the rules the web client reads a room row with
/// (`packages/chat-utils/src/room-thread.ts` in dravr-platform):
///
/// ```swift
/// switch RoomVoice.of(room, humanCoachID: group?.coachUserID) {
/// case .memberWords(let name, let isHumanCoach): MessageBubble(text, sender: .other(...))
/// ...
/// }
/// ```
public enum RoomVoice: Equatable, Sendable {
    /// The reader's own words in the room, such as a line they wrote in the group's bound chat.
    case ownWords
    /// Another member's words. `name` is `nil` when the transcript names no author; the view then
    /// draws no name line and a person symbol for the avatar. `isHumanCoach` when the member is the
    /// group's human coach, whose line carries that role.
    case memberWords(name: String?, isHumanCoach: Bool)
    /// The agent's reply to the reader.
    case agentReplyToReader
    /// The agent's reply to another member, named when the server names them.
    case agentReply(answering: String?)
    /// The group's human coach correcting one of the agent's replies.
    ///
    /// - `coach`: who wrote the correction, when the entry names them.
    /// - `member`: the member the corrected reply answered, when the entry names them.
    /// - `ofReader`: the corrected reply answered the reader.
    /// - `excerpt`: the corrected reply's opening line.
    case correction(coach: String?, member: String?, ofReader: Bool, excerpt: String?)
    /// A member's words that their sharing consent hides from the reader.
    case withheldWords
    /// An agent reply or a correction that the answered member's sharing consent hides.
    case withheldReply

    /// How `room` is drawn.
    ///
    /// - Parameters:
    ///   - room: the row's attribution.
    ///   - humanCoachID: the user id of the group's human coach, when the group has one and it
    ///     has been read; `nil` leaves every member's line without the coach role.
    /// - Returns: the shape the row is drawn in.
    public static func of(_ room: RoomAttribution, humanCoachID: String?) -> Self {
        if room.withheld {
            return room.speaker == .member ? .withheldWords : .withheldReply
        }
        switch room.speaker {
        case .agent:
            return room.own ? .agentReplyToReader : .agentReply(answering: nonEmpty(room.authorName))
        case .correction:
            return .correction(
                coach: nonEmpty(room.correctorName), member: nonEmpty(room.authorName), ofReader: room.own,
                excerpt: nonEmpty(room.corrects?.excerpt))
        default:
            // A member's words, and any speaker this build has never heard of: the entry still
            // carries its author and its words, so it reads as that author's line.
            if room.own {
                return .ownWords
            }
            let isHumanCoach = humanCoachID != nil && room.authorUserID == humanCoachID
            return .memberWords(name: nonEmpty(room.authorName), isHumanCoach: isHumanCoach)
        }
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.isEmpty else {
            return nil
        }
        return text
    }
}

/// The heading over a human coach's correction: whose correction it is and whose reply it corrects.
///
/// ```swift
/// switch CorrectionHeading.of(coach: coach, member: member, ofReader: ofReader) {
/// case .toNamed(let coach, let member): L10n.Chat.roomCorrectionToNamed(coach: coach, name: member)
/// ...
/// case nil: no heading
/// }
/// ```
public enum CorrectionHeading: Equatable, Sendable {
    /// A named coach corrected a reply to the reader.
    case ownNamed(coach: String)
    /// A coach the entry does not name corrected a reply to the reader.
    case own
    /// A named coach corrected a reply to a named member.
    case toNamed(coach: String, member: String)
    /// A coach the entry does not name corrected a reply to a named member.
    case toMember(String)

    /// The heading of a ``RoomVoice/correction(coach:member:ofReader:excerpt:)``, or `nil` when it
    /// corrects a reply to another member the entry does not name: every heading for that case
    /// names the member, and an empty name would leave a hole in the sentence.
    public static func of(coach: String?, member: String?, ofReader: Bool) -> Self? {
        switch (coach, member, ofReader) {
        case (let coach?, _, true): .ownNamed(coach: coach)
        case (nil, _, true): .own
        case (let coach?, let member?, false): .toNamed(coach: coach, member: member)
        case (nil, let member?, false): .toMember(member)
        case (_, nil, false): nil
        }
    }
}
