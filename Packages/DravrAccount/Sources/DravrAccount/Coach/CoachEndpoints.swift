// ABOUTME: The routes of the athlete's coach relationship: the coach, sharing, consents, read log, and two writes.
// ABOUTME: Paths follow dravr-platform `crates/pierre-routes-groups/src/groups.rs`, `coach_reads.rs`, `delegated_connections.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The person's relationship with a group's human coach: its reads, and the writes that answer
/// the one-time notices about it.
///
/// ``memberGroups()`` lists the groups the person belongs to; every other route takes one of
/// their ids. Both writes are first-party: the session's bearer token makes the server serve them
/// as Dravr's own app, the only place a grant and a notice's answer are taken from.
public struct CoachEndpoints: Sendable {
    private enum Path {
        static let groups = "/api/groups/"
        static let memberGroups = "/api/groups/mine"
        static let coachSharing = "/members/me/coach-sharing"
        static let coachConsents = "/members/me/coach-consents"
        static let coachReads = "/members/me/coach-reads"
        static let heldInvite = "/api/user/group-invite"
    }

    private enum Query {
        static let limit = "limit"
    }

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Lists the groups the person is a live member of, each with its human coach
    /// (`GET /api/groups/mine`).
    ///
    /// - Throws: ``AccountError``.
    public func memberGroups() async throws(AccountError) -> MemberGroups {
        try await Wire.read(
            MemberGroups.self, APIRequest(.get, Path.memberGroups), admission: .activeOnly, through: session)
    }

    /// Reads a group and its coach (`GET /api/groups/{id}`). Readable by a member or the coach.
    ///
    /// - Throws: ``AccountError``.
    public func group(_ groupID: String) async throws(AccountError) -> CoachedGroup {
        let path = try Route.path(Path.groups, groupID)
        return try await Wire.read(CoachedGroup.self, APIRequest(.get, path), admission: .activeOnly, through: session)
    }

    /// Reads whether the group's coach sees the person's training.
    ///
    /// - Throws: ``AccountError``.
    public func coachSharing(in groupID: String) async throws(AccountError) -> CoachSharing {
        let path = try Route.path(Path.groups, groupID, Path.coachSharing)
        return try await Wire.read(CoachSharing.self, APIRequest(.get, path), admission: .activeOnly, through: session)
    }

    /// Reads what the person lets the group's coach do beyond reading their training.
    ///
    /// - Throws: ``AccountError``.
    public func coachConsents(in groupID: String) async throws(AccountError) -> CoachConsents {
        let path = try Route.path(Path.groups, groupID, Path.coachConsents)
        return try await Wire.read(CoachConsents.self, APIRequest(.get, path), admission: .activeOnly, through: session)
    }

    /// Starts or stops sharing the person's training with the group's coach
    /// (`PUT /api/groups/{id}/members/me/coach-sharing`) and returns the sharing as stored. From
    /// Dravr's app, either answer also answers the notice of the coach's AI tools.
    ///
    /// - Throws: ``AccountError``.
    public func setCoachSharing(_ consent: Bool, in groupID: String) async throws(AccountError) -> CoachSharing {
        let path = try Route.path(Path.groups, groupID, Path.coachSharing)
        let request = APIRequest(.put, path, body: try Wire.body(CoachSharingBody(consent: consent)))
        return try await Wire.read(CoachSharing.self, request, admission: .activeOnly, through: session)
    }

    /// Sends the person's answer for one thing their coach may do
    /// (`PUT /api/groups/{id}/members/me/coach-consents`) and returns the consents as stored. The
    /// server stamps every answer, one that keeps the value as it stands included, which clears
    /// that consent's notice.
    ///
    /// - Throws: ``AccountError``.
    public func setCoachConsent(_ answer: CoachConsentAnswer, in groupID: String) async throws(AccountError)
        -> CoachConsents
    {
        let path = try Route.path(Path.groups, groupID, Path.coachConsents)
        let request = APIRequest(.put, path, body: try Wire.body(CoachConsentsBody(answer)))
        return try await Wire.read(CoachConsents.self, request, admission: .activeOnly, through: session)
    }

    /// Reads the person's own record of the coach's reads, newest first.
    ///
    /// - Parameters:
    ///   - groupID: the group whose coach's reads to list.
    ///   - limit: how many reads to ask for, 1 to 200; `nil` leaves it to the server (50).
    /// - Returns: the reads and how long they stay listed.
    /// - Throws: ``AccountError``.
    public func coachReads(in groupID: String, limit: Int? = nil) async throws(AccountError) -> CoachReads {
        let path = try Route.path(Path.groups, groupID, Path.coachReads)
        let query = limit.map { [FormField(Query.limit, String($0))] } ?? []
        return try await Wire.read(
            CoachReads.self, APIRequest(.get, path, query: query), admission: .activeOnly, through: session)
    }

    /// Reads the group invite the server holds for the account. Open to a pending account.
    ///
    /// - Throws: ``AccountError``.
    public func heldInvite() async throws(AccountError) -> HeldInvite {
        try await Wire.read(
            HeldInvite.self, APIRequest(.get, Path.heldInvite), admission: .anyStanding, through: session)
    }
}

/// One answer the person gives about what their coach may do, as a switch or a notice's buttons
/// send it.
public enum CoachConsentAnswer: Equatable, Sendable {
    /// Let the AI tools the coach connects to Dravr include the person in the group overview
    /// (`true`), or stop them (`false`).
    case assistantRead(Bool)
    /// Keep the missed-session check on (`true`) or turn it off (`false`).
    case missedSessionCheck(Bool)
    /// Turn routine detection on (`true`) or leave it off (`false`, "Not now").
    case routineDetection(Bool)
}

/// The body of `PUT /api/groups/{id}/members/me/coach-sharing`.
private struct CoachSharingBody: Encodable, Sendable {
    let consent: Bool
}

/// The body of `PUT /api/groups/{id}/members/me/coach-consents`: the one consent answered. A
/// consent left out stays as it stands, so the other keys are never sent.
private struct CoachConsentsBody: Encodable, Sendable {
    var assistantRead: Bool?
    var missedSessionCheck: Bool?
    var routineDetection: Bool?

    init(_ answer: CoachConsentAnswer) {
        switch answer {
        case .assistantRead(let granted): assistantRead = granted
        case .missedSessionCheck(let keepOn): missedSessionCheck = keepOn
        case .routineDetection(let turnOn): routineDetection = turnOn
        }
    }

    enum CodingKeys: String, CodingKey {
        case assistantRead = "assistant_read"
        case missedSessionCheck = "missed_session_check"
        case routineDetection = "routine_detection"
    }
}
