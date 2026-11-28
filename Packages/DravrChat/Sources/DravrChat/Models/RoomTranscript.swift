// ABOUTME: The shared read model of a group room: every member's words and the agent's replies to them.
// ABOUTME: Mirrors GroupTranscriptResponse; a withheld entry keeps its place and carries no author and no words.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Who an entry of the room speaks as.
///
/// Open-ended, so a speaker this build has never heard of still decodes.
public struct TranscriptSpeaker: RawRepresentable, Hashable, Codable, Sendable {
    /// The speaker as the server spells it.
    public let rawValue: String

    /// Creates a speaker from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A member's own words.
    public static let member = Self(rawValue: "member")
    /// The agent's reply. The wire calls the agent `coach`; the group's human coach is never
    /// this speaker.
    public static let agent = Self(rawValue: "coach")
    /// The group's human coach correcting one of the agent's replies.
    public static let correction = Self(rawValue: "correction")
}

/// One member of the room's roster.
public struct TranscriptMember: Decodable, Equatable, Sendable {
    /// The member's user id.
    public let userID: String
    /// Their display name, else their email.
    public let displayName: String?
    /// Their role in the group: `owner`, `admin` or `member`.
    public let role: String
    /// Whether they share their words and data with the group.
    public let peerSharingConsent: Bool

    private enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
        case role
        case peerSharingConsent = "peer_sharing_consent"
    }
}

/// The agent reply a correction is linked to.
public struct CorrectedReply: Decodable, Equatable, Sendable {
    /// The reply's transcript entry id: its room row on another member's thread.
    public let entryID: String
    /// The reply's message row: its own row on the thread of the member it answered.
    public let messageID: String?
    /// The reply's opening, one line.
    public let excerpt: String

    private enum CodingKeys: String, CodingKey {
        case entryID = "entry_id"
        case messageID = "message_id"
        case excerpt
    }
}

/// The human coach who wrote a correction: the coach at the time, not the group's current one.
public struct Corrector: Decodable, Equatable, Sendable {
    /// The coach's user id.
    public let userID: String
    /// The coach's display name, else their email.
    public let displayName: String?

    private enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
    }
}

/// One utterance of the room.
public struct TranscriptEntry: Decodable, Equatable, Identifiable, Sendable {
    /// The entry id, and the cursor for the page before it. Never a message row's id.
    public let id: String
    /// Who the entry speaks as.
    public let speaker: TranscriptSpeaker
    /// The author's sharing consent hides the entry from the reader: it has no author and no
    /// words, and is drawn as a placeholder, never dropped.
    public let withheld: Bool
    /// The entry is attributed to the reader: their own words, or the agent's reply to them.
    public let own: Bool
    /// The member the entry is attributed to. For the agent's reply, the member it answered.
    public let authorUserID: String?
    /// That member's display name, else their email.
    public let authorDisplayName: String?
    /// The words.
    public let content: String?
    /// The message row the entry was fanned out from. `nil` for chatter captured from the
    /// group's bound messaging chat, and for a withheld entry.
    public let messageID: String?
    /// The reply a correction corrects.
    public let corrects: CorrectedReply?
    /// The coach who wrote a correction.
    public let corrector: Corrector?
    /// When the utterance was recorded.
    public let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case speaker
        case withheld
        case own
        case authorUserID = "author_user_id"
        case authorDisplayName = "author_display_name"
        case content
        case messageID = "message_id"
        case corrects
        case corrector
        case createdAt = "created_at"
    }
}

/// One page of `GET /api/chat/groups/{id}/transcript`.
public struct RoomTranscript: Decodable, Equatable, Sendable {
    /// The group whose room this is.
    public let groupID: String
    /// Every active member, sharing or not.
    public let members: [TranscriptMember]
    /// The page's entries, oldest first.
    public let entries: [TranscriptEntry]

    private enum CodingKeys: String, CodingKey {
        case groupID = "group_id"
        case members
        case entries
    }
}
