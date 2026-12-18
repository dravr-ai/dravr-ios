// ABOUTME: How the athlete's settings read one coach relationship: whose it is, what the coach may do, what a read was.
// ABOUTME: Pure readings of the group, sharing, consents, read log and refusals; due notices and writable rows too.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI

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

    /// The write that sets this consent to `granted`, for the consents the web's Group info →
    /// Sharing writes beside coach sharing; `nil` for wellness and health records, whose web block
    /// ("What your human coach can do") asks before a revoke and ties one to the other, so this
    /// screen shows them and does not write them.
    public func answer(granting granted: Bool) -> CoachConsentAnswer? {
        switch kind {
        case .assistant: .assistantRead(granted)
        case .missedSessions: .missedSessionCheck(granted)
        case .routineDetection: .routineDetection(granted)
        case .wellness, .healthRecords: nil
        }
    }
}

extension CoachRelationship {
    /// The coach's name as the person's settings show it, when this group has a human coach who
    /// is not the person reading: a coach reads their own group's settings as its coach, not as
    /// someone coached.
    public func coachName(viewerID: String) -> String? {
        CoachNaming.name(coachID: group.coachUserID, displayName: group.coachDisplayName, viewerID: viewerID)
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

/// A notice the person is told once about their coach, until they answer it.
public enum CoachNotice: Equatable, Sendable, CaseIterable {
    /// AI tools the coach connects to Dravr read the person by name: keep sharing or stop.
    case assistant
    /// The coach is told of the planned sessions the person missed: keep on or turn off.
    case missedSessions
    /// May the coach be told of a break unusual for the person: turn on or not now.
    case routineDetection
}

extension CoachRelationship {
    /// The notices the server says are due, in the order the web's Group info shows them. The
    /// server owes none to a person who does not share with the coach.
    public var dueNotices: [CoachNotice] {
        let due: [(CoachNotice, Bool)] = [
            (.assistant, sharing.assistantNoticeDue),
            (.missedSessions, consents.missedSessionNoticeDue),
            (.routineDetection, consents.routineDetectionNoticeDue),
        ]
        return due.filter { $0.1 }.map { $0.0 }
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

/// Why the server refused a write of the coach relationship, when its refusal names a cause the
/// coach's screen can say and offer a way past.
public enum CoachWriteRefusal: Equatable, Sendable {
    /// A grant the server takes only from Dravr's own app (`require_app_for_grant` in dravr-platform
    /// `pierre-services/src/coach_consents.rs`): the request did not reach it as the app, so nothing
    /// was stored. A revoke goes through from anywhere, and the web app grants.
    case grantNeedsApp

    /// `details.reason` of ``grantNeedsApp``, as the server writes it (`GRANT_NEEDS_APP`).
    static let grantNeedsAppReason = "consent_grant_needs_app"

    /// The cause `error` names; `nil` for any other failure, which the screen words generically.
    public init?(_ error: AccountError) {
        guard case .server(let server) = error.apiError, server.refusal == .permissionDenied,
            server.reason == Self.grantNeedsAppReason
        else {
            return nil
        }
        self = .grantNeedsApp
    }
}
