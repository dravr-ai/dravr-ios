// ABOUTME: The athletes whose own room words the coach has not read, as GET /api/coach/unread counts them.
// ABOUTME: Mirrors the answer of dravr-platform `crates/pierre-server/src/services/coach_unread.rs`; the app never recounts it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One athlete the server counts unread, and the room that holds their unread words.
public struct UnreadAthlete: Decodable, Equatable, Sendable {
    /// The athlete's user id.
    public let userID: String
    /// The group of the athlete's one-athlete room: the room a tap opens, so reading it clears
    /// the athlete, even when the coach has never opened that room.
    public let groupID: String

    /// Creates an entry.
    public init(userID: String, groupID: String) {
        self.userID = userID
        self.groupID = groupID
    }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case groupID = "group_id"
    }
}

/// The answer of `GET /api/coach/unread`.
///
/// The server counts an athlete when their one-athlete room holds at least one of their own words
/// the coach may read, newer than the coach's read marker in that room (or in a room the coach has
/// never opened). The agent's replies and rooms of several athletes are not counted. The count is
/// the server's single source: the Athlètes tab badges it as it is.
public struct CoachUnread: Decodable, Equatable, Sendable {
    /// How many athletes have unread room words.
    public let unreadAthletes: Int
    /// Who they are, each once, with the room to open.
    public let athletes: [UnreadAthlete]

    /// Creates an answer.
    public init(unreadAthletes: Int, athletes: [UnreadAthlete]) {
        self.unreadAthletes = unreadAthletes
        self.athletes = athletes
    }

    /// The room holding `athleteUserID`'s unread words, or `nil` when the server counts none for them.
    public func groupID(of athleteUserID: String) -> String? {
        athletes.first { $0.userID == athleteUserID }?.groupID
    }

    enum CodingKeys: String, CodingKey {
        case unreadAthletes = "unread_athletes"
        case athletes
    }
}
