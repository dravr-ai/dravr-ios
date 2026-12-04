// ABOUTME: Where a coach's tap on an athlete leads: their room of one athlete with the private lane, or the coach's own thread.
// ABOUTME: Decided from what the server names: the unread room, a room row whose solo_athlete is the athlete, else the work thread.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A coach's private lane in a room of one athlete: the coach's own thread about that athlete
/// (carnet#1070), whose rows the room draws inline for the coach alone.
///
/// The server keeps the lane apart from the room by construction: a turn sent to the work thread
/// writes no room entry, so the athlete never reads it (carnet#1249, Design B).
public struct PrivateLane: Hashable, Sendable {
    /// The room's one athlete.
    public let athleteUserID: String
    /// The athlete's name, which the lane's note and the composer name.
    public let athleteName: String
    /// The group the work thread acts under: the room's.
    public let groupID: String
    /// The coach's work thread, when the conversation list holds it; `nil` until the first
    /// private send opens it.
    public let workConversationID: String?

    /// Creates a lane.
    public init(athleteUserID: String, athleteName: String, groupID: String, workConversationID: String?) {
        self.athleteUserID = athleteUserID
        self.athleteName = athleteName
        self.groupID = groupID
        self.workConversationID = workConversationID
    }
}

/// Where a coach's tap on one athlete leads.
public enum AthleteRoomRoute: Equatable, Sendable {
    /// The room the coach shares with the athlete alone and the agent: the room's thread, with
    /// the coach's private lane drawn in it and offered in the composer.
    case room(ConversationSummary, lane: PrivateLane)
    /// The athlete's room of one athlete that the server counts unread and the coach holds no
    /// copy of yet, never having opened it: the coach's copy is opened
    /// (`POST /api/chat/groups/{id}/room`) and shown as ``room(_:lane:)`` is, so reading it
    /// clears the athlete.
    case unopenedRoom(groupID: String, lane: PrivateLane)
    /// No such room in the coach's list: the coach's own thread about the athlete under
    /// `groupID`, which only the coach and the agent read.
    case workThread(groupID: String)

    /// The route to `athlete` from the coach's conversation `list`.
    ///
    /// A room row qualifies when the server names `athlete` as its one athlete (`solo_athlete`,
    /// which it sends to the group's coach alone) in one of `groupIDs`, the athlete's groups in
    /// roster order; the first such row wins. The lane's work thread is the list's row about
    /// `athlete` under that room's group. Without such a room, the work thread is opened under
    /// the athlete's first group. An athlete whose groups are not known (a roster page not read
    /// yet) is looked for in `list` itself: a room naming them, then a work thread about them.
    ///
    /// `unreadGroupID` is the room `GET /api/coach/unread` names for the athlete. It is looked at
    /// first, so the tap opens the room whose words the badge counts, and it is opened even when
    /// the list holds no copy of it for the coach: a tap on an unread athlete always reads what
    /// made them unread. `nil` when no group is known for the athlete.
    public static func of(
        athleteUserID: String, athleteName: String, groupIDs: [String], unreadGroupID: String? = nil,
        in list: [ConversationSummary]
    ) -> Self? {
        let known = groupIDs.isEmpty ? groups(of: athleteUserID, in: list) : groupIDs
        let ordered = unreadGroupID.map { unread in [unread] + known.filter { $0 != unread } } ?? known
        for groupID in ordered {
            let work = list.first { row in
                row.groupID == nil && row.subjectUserID == athleteUserID && row.subjectGroupID == groupID
            }
            let lane = PrivateLane(
                athleteUserID: athleteUserID, athleteName: athleteName, groupID: groupID,
                workConversationID: work?.id)
            let room = list.first { row in
                row.groupID == groupID && row.archivedAt == nil && row.soloAthlete?.userID == athleteUserID
            }
            if let room {
                return .room(room, lane: lane)
            }
            if groupID == unreadGroupID {
                return .unopenedRoom(groupID: groupID, lane: lane)
            }
        }
        return ordered.first.map { .workThread(groupID: $0) }
    }

    /// The groups `list` places `athleteUserID` in, in list order: those of the rooms naming them
    /// as their one athlete, then those of the coach's work threads about them.
    private static func groups(of athleteUserID: String, in list: [ConversationSummary]) -> [String] {
        let rooms = list.filter { $0.soloAthlete?.userID == athleteUserID }.compactMap(\.groupID)
        let threads = list.filter { $0.groupID == nil && $0.subjectUserID == athleteUserID }.compactMap(
            \.subjectGroupID)
        var seen = Set<String>()
        return (rooms + threads).filter { seen.insert($0).inserted }
    }
}
