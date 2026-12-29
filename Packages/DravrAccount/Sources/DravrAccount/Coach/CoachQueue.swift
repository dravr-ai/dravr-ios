// ABOUTME: Sorts the coach's athletes: who needs them, most pressing first, who is fine, and whose training is not shown.
// ABOUTME: Joins the morning digest and the roster; the order inside each source is the server's, never re-derived here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One athlete who needs the coach, with everything that waits on the coach about them.
public struct CoachQueueItem: Equatable, Identifiable, Sendable {
    /// The athlete's user id.
    public let id: String
    /// Their name.
    public let name: String
    /// Their roster row; `nil` while the page holding it is not read.
    public let athlete: RosterAthlete?
    /// The pain, illness or pause they reported today.
    public let alert: AlertedAthlete?
    /// The proposal waiting on the coach's call.
    public let decision: DigestDecision?
    /// The reasons not yet handled, most pressing first.
    public let reasons: [AttentionReason]
}

/// The coach's athletes as their home lays them out.
public struct CoachQueue: Equatable, Sendable {
    /// Those who need the coach: pain, illness or a pause first, then the proposals, which have an
    /// hour, then the server's reasons by rank.
    public let needing: [CoachQueueItem]
    /// Those who share their training and have nothing waiting on the coach, in roster order.
    public let calm: [RosterAthlete]
    /// Those whose training the coach cannot see and who have nothing waiting, in roster order.
    public let unread: [RosterAthlete]

    /// Sorts the athletes of `digest` and `roster`. Either can be missing: what the other says stands.
    public init(digest: CoachDigest?, roster: [RosterAthlete]) {
        let rows = Dictionary(roster.map { ($0.userID, $0) }) { first, _ in first }
        let alerts = digest?.checkIns.alerted ?? []
        let decisions = digest?.decisions ?? []
        let byRank = roster.filter { !$0.openReasons.isEmpty }
            .sorted { ($0.openReasons.first?.rank ?? .max) < ($1.openReasons.first?.rank ?? .max) }
        var held: Set<String> = []
        let named =
            alerts.map { ($0.athleteUserID, $0.name) } + decisions.map { ($0.athleteUserID, $0.name) }
            + byRank.map { ($0.userID, $0.name) }
        needing = named.compactMap { id, name in
            guard held.insert(id).inserted else {
                return nil
            }
            return CoachQueueItem(
                id: id, name: name, athlete: rows[id], alert: alerts.first { $0.athleteUserID == id },
                decision: decisions.first { $0.athleteUserID == id }, reasons: rows[id]?.openReasons ?? [])
        }
        let others = roster.filter { !held.contains($0.userID) }
        calm = others.filter { $0.status == .shared }
        unread = others.filter { $0.status != .shared }
    }
}
