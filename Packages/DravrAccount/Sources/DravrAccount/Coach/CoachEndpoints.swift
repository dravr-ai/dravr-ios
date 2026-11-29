// ABOUTME: The read routes of the athlete's coach relationship: the group's coach, sharing, consents, the read log.
// ABOUTME: Paths follow dravr-platform `crates/pierre-routes-groups/src/groups.rs`, `coach_reads.rs`, `delegated_connections.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The read side of the person's relationship with a group's human coach.
///
/// ``memberGroups()`` lists the groups the person belongs to; every other read takes one of
/// their ids.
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
