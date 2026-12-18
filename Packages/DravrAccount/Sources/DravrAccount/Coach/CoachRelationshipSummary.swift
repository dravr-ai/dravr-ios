// ABOUTME: What the person's human coach and the coach's AI tools get from them right now, read from one relationship.
// ABOUTME: The coach's screen leads with it; it reads the sharing and the consents the server holds and adds nothing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One thing a coach relationship hands the coach or the coach's AI tools, as the summary atop the
/// coach's screen names it.
public enum CoachSharedItem: Equatable, Sendable, CaseIterable {
    /// The person's training.
    case training
    /// Their plan.
    case plan
    /// Their messages in the group's chat.
    case messages
    /// Their sleep, HRV, resting heart rate, weight, readiness and daily notes.
    case wellness
    /// Their health records: lab results, clinical records, blood glucose.
    case healthRecords
    /// Their place in the group overview of the coach's AI tools, with their activity history.
    case groupOverview
    /// The planned sessions they miss.
    case missedSessions
    /// The breaks longer than usual for them.
    case unusualBreaks
}

/// What the person's human coach and the coach's AI tools get from them right now.
///
/// Every coach read passes the coaching gates, which ask for the person's coach sharing
/// (`coached_athlete_access` in dravr-platform `pierre-services/src/member_reads.rs`), and the
/// coach's AI tools include only a member who shares (`includes_assistant` in `coach_roster.rs`).
/// So while the person does not share, the lists are empty whatever else they granted; the
/// consents stay as answered and apply again once they share.
public struct CoachSharingSummary: Equatable, Sendable {
    /// Whether the person shares their training with the coach.
    public let isSharing: Bool
    /// What the coach sees, in the order the summary lists it.
    public let seen: [CoachSharedItem]
    /// What the AI tools the coach connects to Dravr can read: the training and the plan by name
    /// while the person shares, their wellness under its consent, whose copy names the tools as
    /// readers, and their place in the group overview under its own. Never the health records:
    /// those tools do not get them.
    public let readByTools: [CoachSharedItem]
    /// What the coach is told about the person, with the counts.
    public let told: [CoachSharedItem]
    /// What the relationship offers and the person does not grant: the data the coach could see
    /// and does not.
    public let withheld: [CoachSharedItem]

    /// Creates a summary. ``CoachRelationship/summary`` reads one from a relationship; a preview
    /// builds one to stand for it.
    public init(
        isSharing: Bool, seen: [CoachSharedItem], readByTools: [CoachSharedItem], told: [CoachSharedItem],
        withheld: [CoachSharedItem]
    ) {
        self.isSharing = isSharing
        self.seen = seen
        self.readByTools = readByTools
        self.told = told
        self.withheld = withheld
    }
}

extension CoachRelationship {
    /// What the coach and the coach's AI tools get from the person right now. A consent the
    /// relationship does not support is neither seen nor withheld.
    public var summary: CoachSharingSummary {
        guard sharing.consent else {
            return CoachSharingSummary(isSharing: false, seen: [], readByTools: [], told: [], withheld: [])
        }
        let wellness = consents.wellnessRead
        let records = consents.sensitiveRecordsRead
        return CoachSharingSummary(
            isSharing: true,
            seen: [.training, .plan, .messages] + Self.granted([(.wellness, wellness), (.healthRecords, records)]),
            readByTools: [.training, .plan]
                + Self.granted([(.wellness, wellness), (.groupOverview, consents.assistantRead)]),
            told: Self.granted([
                (.missedSessions, consents.missedSessionCheck), (.unusualBreaks, consents.routineDetection),
            ]),
            withheld: [(CoachSharedItem.wellness, wellness), (.healthRecords, records)]
                .filter { $0.1.supported && !$0.1.granted }.map(\.0))
    }

    /// The items of `consents` the relationship supports and the person grants, in order.
    private static func granted(_ consents: [(CoachSharedItem, CoachConsent)]) -> [CoachSharedItem] {
        consents.filter { $0.1.supported && $0.1.granted }.map(\.0)
    }
}
