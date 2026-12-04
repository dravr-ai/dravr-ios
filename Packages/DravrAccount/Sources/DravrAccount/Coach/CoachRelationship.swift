// ABOUTME: The athlete's side of a human-coach relationship in one group: who coaches, what they may see, what they read.
// ABOUTME: Mirrors the group, coach-sharing, coach-consents and coach-reads answers of dravr-platform `pierre-routes-groups`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The part of `GET /api/groups/{id}` that says who coaches the group.
///
/// The human coach is not a group role and holds no membership: a group names its coach here.
public struct CoachedGroup: Decodable, Equatable, Identifiable, Sendable {
    /// The group's id.
    public let id: String
    /// The group's name.
    public let name: String
    /// The AI agent's title in the reader's language; `nil` when the agent cannot be read.
    public let agentTitle: String?
    /// The human coach's user id; `nil` when the group has no coach.
    public let coachUserID: String?
    /// The human coach's display name, else their email; `nil` when the group has no coach.
    public let coachDisplayName: String?
    /// Whether the group is active.
    public let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case agentTitle = "agent_title"
        case coachUserID = "coach_user_id"
        case coachDisplayName = "coach_display_name"
        case isActive = "is_active"
    }
}

/// The caller's own coach sharing in a group (`GET /api/groups/{id}/members/me/coach-sharing`, and
/// the answer of its `PUT`).
public struct CoachSharing: Decodable, Equatable, Sendable {
    /// Whether the group's human coach sees the person's training, plan and messages in the
    /// group's chat. Joining grants it.
    public let consent: Bool
    /// Whether the app still owes the person, once, the notice that AI tools the coach connects
    /// to Dravr read them by name while they share.
    public let assistantNoticeDue: Bool

    enum CodingKeys: String, CodingKey {
        case consent
        case assistantNoticeDue = "assistant_notice_due"
    }
}

/// One thing the person may let their coach do beyond reading their training.
public struct CoachConsent: Equatable, Sendable {
    /// Whether it is granted now.
    public let granted: Bool
    /// When the person last answered; `nil` while they never did.
    public let answeredAt: Date?
    /// Whether the relationship offers it at all (the group has a coach, a platform takes it).
    public let supported: Bool
}

/// What the person lets their group's human coach do
/// (`GET /api/groups/{id}/members/me/coach-consents`, and the answer of its `PUT`).
public struct CoachConsents: Decodable, Equatable, Sendable {
    /// The coach puts workouts on the person's coaching-platform calendar.
    public let calendarWrite: CoachConsent
    /// The coach reads sleep, HRV, resting heart rate, weight, readiness and daily notes.
    public let wellnessRead: CoachConsent
    /// Why the person's links sync none of their wellness whatever they grant, when something does.
    public let wellnessReadSkipped: String?
    /// Whether a standing wellness grant predates its widening and the person is asked to keep it.
    public let wellnessNoticeDue: Bool
    /// The AI assistant the coach connects to Dravr includes the person in the coach's roster tools.
    public let assistantRead: CoachConsent
    /// The coach is told when planned sessions on consecutive days have no matching activity.
    public let missedSessionCheck: CoachConsent
    /// Whether the person is still to be told, once, that ``missedSessionCheck`` is on.
    public let missedSessionNoticeDue: Bool
    /// The coach is told when the person's current break is unusual for them.
    public let routineDetection: CoachConsent
    /// Whether the person is still to be asked, once, for ``routineDetection``.
    public let routineDetectionNoticeDue: Bool
    /// The coach may read the person's health records now: granted and not lapsed.
    public let sensitiveRecordsRead: CoachConsent
    /// When the health-records grant lapses; `nil` while it holds until revoked.
    public let sensitiveRecordsReadUntil: Date?

    enum CodingKeys: String, CodingKey {
        case calendarWrite = "calendar_write"
        case calendarWriteAt = "calendar_write_at"
        case calendarWriteSupported = "calendar_write_supported"
        case wellnessRead = "wellness_read"
        case wellnessReadAt = "wellness_read_at"
        case wellnessReadSupported = "wellness_read_supported"
        case wellnessReadSkipped = "wellness_read_skipped"
        case wellnessNoticeDue = "wellness_notice_due"
        case assistantRead = "assistant_read"
        case assistantReadAt = "assistant_read_at"
        case assistantReadSupported = "assistant_read_supported"
        case missedSessionCheck = "missed_session_check"
        case missedSessionCheckAt = "missed_session_check_at"
        case missedSessionCheckSupported = "missed_session_check_supported"
        case missedSessionNoticeDue = "missed_session_notice_due"
        case routineDetection = "routine_detection"
        case routineDetectionAt = "routine_detection_at"
        case routineDetectionSupported = "routine_detection_supported"
        case routineDetectionNoticeDue = "routine_detection_notice_due"
        case sensitiveRecordsRead = "sensitive_t2_read"
        case sensitiveRecordsReadAt = "sensitive_t2_read_at"
        case sensitiveRecordsReadUntil = "sensitive_t2_read_until"
        case sensitiveRecordsReadSupported = "sensitive_t2_read_supported"
    }

    /// Decodes the flat document: each consent arrives as three sibling keys.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func consent(_ granted: CodingKeys, _ answeredAt: CodingKeys, _ supported: CodingKeys) throws -> CoachConsent {
            CoachConsent(
                granted: try container.decode(Bool.self, forKey: granted),
                answeredAt: try container.decodeIfPresent(Date.self, forKey: answeredAt),
                supported: try container.decode(Bool.self, forKey: supported))
        }
        calendarWrite = try consent(.calendarWrite, .calendarWriteAt, .calendarWriteSupported)
        wellnessRead = try consent(.wellnessRead, .wellnessReadAt, .wellnessReadSupported)
        wellnessReadSkipped = try container.decodeIfPresent(String.self, forKey: .wellnessReadSkipped)
        wellnessNoticeDue = try container.decode(Bool.self, forKey: .wellnessNoticeDue)
        assistantRead = try consent(.assistantRead, .assistantReadAt, .assistantReadSupported)
        missedSessionCheck = try consent(.missedSessionCheck, .missedSessionCheckAt, .missedSessionCheckSupported)
        missedSessionNoticeDue = try container.decode(Bool.self, forKey: .missedSessionNoticeDue)
        routineDetection = try consent(.routineDetection, .routineDetectionAt, .routineDetectionSupported)
        routineDetectionNoticeDue = try container.decode(Bool.self, forKey: .routineDetectionNoticeDue)
        sensitiveRecordsRead = try consent(
            .sensitiveRecordsRead, .sensitiveRecordsReadAt, .sensitiveRecordsReadSupported)
        sensitiveRecordsReadUntil = try container.decodeIfPresent(Date.self, forKey: .sensitiveRecordsReadUntil)
    }
}

/// One read of the person's data by the group's human coach, through their agent.
public struct CoachRead: Decodable, Equatable, Sendable {
    /// The coach who read, by display name; `nil` once their account is gone.
    public let coachName: String?
    /// The tool the coach's agent read the data through.
    public let tool: String
    /// Which kind of data the read reached: `training` or `wellness`.
    public let dataClass: String
    /// When the coach read it.
    public let readAt: Date
    /// Whether the read was served to an AI tool the coach connects to Dravr from outside it.
    public let servedToAssistant: Bool
    /// Whether a Dravr admin made the read in a support session, acting as the coach.
    public let supportRead: Bool

    enum CodingKeys: String, CodingKey {
        case coachName = "coach_name"
        case tool
        case dataClass = "data_class"
        case readAt = "read_at"
        case servedToAssistant = "served_to_assistant"
        case supportRead = "support_read"
    }
}

/// The person's own record of their coach's reads in a group, newest first
/// (`GET /api/groups/{id}/members/me/coach-reads`).
public struct CoachReads: Decodable, Equatable, Sendable {
    /// The reads.
    public let reads: [CoachRead]
    /// How many months a read is listed before it is purged.
    public let retentionMonths: Int

    enum CodingKeys: String, CodingKey {
        case reads
        case retentionMonths = "retention_months"
    }
}

/// Everything one group says about the person's human coach.
public struct CoachRelationship: Equatable, Sendable {
    /// The group and its coach.
    public let group: CoachedGroup
    /// Whether the coach sees the person's training.
    public let sharing: CoachSharing
    /// What the coach may do beyond that.
    public let consents: CoachConsents

    /// Whether a human coach is attached to the group.
    public var hasCoach: Bool {
        group.coachUserID != nil
    }
}

/// The group invite the server holds for the signed-in account (`GET /api/user/group-invite`).
public struct HeldInvite: Decodable, Equatable, Sendable {
    /// The invite, or `nil` when the server holds none. The code itself never comes back.
    public let held: HeldGroupInvite?
}

/// A held group invite, as the invite card shows it.
public struct HeldGroupInvite: Decodable, Equatable, Sendable {
    /// `member` for an athlete's invite, `coach` for the group's coach seat.
    public let kind: String
    /// The group's name.
    public let groupName: String
    /// Who sent the link; `nil` without a display name.
    public let inviterName: String?
    /// One or two initials for the avatar; `nil` with the name.
    public let inviterInitials: String?
    /// Whether the group has a human coach, who reads a member's training.
    public let hasCoach: Bool
    /// That coach's first name and last initial; `nil` without a coach or a name.
    public let coachName: String?
    /// When the account took the hold.
    public let heldAt: Date
    /// `pending`, or `group_full` when a full group refused the join and the hold waits for a seat.
    public let state: String

    enum CodingKeys: String, CodingKey {
        case kind
        case groupName = "group_name"
        case inviterName = "inviter_name"
        case inviterInitials = "inviter_initials"
        case hasCoach = "has_coach"
        case coachName = "coach_name"
        case heldAt = "held_at"
        case state
    }
}
