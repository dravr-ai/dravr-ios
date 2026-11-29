// ABOUTME: How the athlete's settings read one coach relationship: whose it is, what the coach may do, what a read was.
// ABOUTME: Pure readings of the group, consents and read log the server returned; the app words them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One thing the person lets their coach do beyond reading their training, as settings lists it.
public enum CoachConsentKind: Equatable, Sendable, CaseIterable {
    /// The coach sees sleep, HRV, resting heart rate, weight, readiness and daily notes.
    case wellness
    /// The AI tools the coach connects to Dravr include the person in the group overview.
    case assistant
    /// The coach is told when planned sessions are missed.
    case missedSessions
    /// The coach is told when a break is unusual for the person.
    case routineDetection
    /// The coach may read the person's health records.
    case healthRecords
}

/// One consent row: what it is and whether it is granted.
public struct CoachConsentRow: Equatable, Sendable, Identifiable {
    /// What the consent lets the coach do.
    public let kind: CoachConsentKind
    /// Whether the person grants it now.
    public let granted: Bool

    /// The kind, which is unique in a relationship.
    public var id: CoachConsentKind { kind }
}

extension CoachRelationship {
    /// The coach's name as the person's settings show it, when this group has a human coach who
    /// is not the person reading: a coach reads their own group's settings as its coach, not as
    /// someone coached.
    public func coachName(viewerID: String) -> String? {
        guard let coach = group.coachUserID, coach != viewerID else {
            return nil
        }
        return group.coachDisplayName
    }

    /// The consents the relationship offers, in the order settings lists them. A consent the
    /// relationship does not support is left out. Calendar write is left out too: its sentence
    /// names the coaching platform, which these answers do not carry.
    public var consentRows: [CoachConsentRow] {
        let all: [(CoachConsentKind, CoachConsent)] = [
            (.wellness, consents.wellnessRead),
            (.assistant, consents.assistantRead),
            (.missedSessions, consents.missedSessionCheck),
            (.routineDetection, consents.routineDetection),
            (.healthRecords, consents.sensitiveRecordsRead),
        ]
        return all.filter { $0.1.supported }.map { CoachConsentRow(kind: $0.0, granted: $0.1.granted) }
    }
}

/// The kind of data one coach read reached.
public enum CoachReadClass: Equatable, Sendable {
    /// Training: activities, plan, load.
    case training
    /// Wellness: sleep, HRV, readiness.
    case wellness
    /// A class this build does not know.
    case other

    /// The class `read` names.
    public init(_ read: CoachRead) {
        self =
            switch read.dataClass {
            case "training": .training
            case "wellness": .wellness
            default: .other
            }
    }
}
