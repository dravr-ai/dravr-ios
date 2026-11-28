// ABOUTME: The observable coach relationship of one group, and the invite the server holds for the account.
// ABOUTME: Read-only: it shows who coaches the person, what that coach may see and what they read.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What a "my coach" screen renders from, for one group.
///
/// ```swift
/// @State private var coach = CoachRelationshipModel(session: session, groupID: room.groupID)
/// ...
/// .task { await coach.load() }
/// ```
@MainActor
@Observable
public final class CoachRelationshipModel {
    /// The group this model reads.
    public let groupID: String
    /// The group's coach, the person's sharing and their consents.
    public private(set) var relationship = Loadable<CoachRelationship>()
    /// The person's record of the coach's reads.
    public private(set) var reads = Loadable<CoachReads>()

    private let endpoints: CoachEndpoints

    /// Creates the model for one group over the signed-in session.
    public init(session: SessionManager, groupID: String) {
        self.groupID = groupID
        self.endpoints = CoachEndpoints(session: session)
    }

    /// Loads the relationship. Call it again to refresh.
    public func load() async {
        let ticket = relationship.begin()
        do {
            let group = try await endpoints.group(groupID)
            let sharing = try await endpoints.coachSharing(in: groupID)
            let consents = try await endpoints.coachConsents(in: groupID)
            relationship.succeed(CoachRelationship(group: group, sharing: sharing, consents: consents), for: ticket)
        } catch {
            relationship.fail(error, for: ticket)
        }
    }

    /// Loads the person's record of the coach's reads. Call it again to refresh.
    public func loadReads(limit: Int? = nil) async {
        let ticket = reads.begin()
        do {
            reads.succeed(try await endpoints.coachReads(in: groupID, limit: limit), for: ticket)
        } catch {
            reads.fail(error, for: ticket)
        }
    }
}

/// The group invite the server holds for the signed-in account, for the screen that offers to
/// join it.
@MainActor
@Observable
public final class HeldInviteModel {
    /// The held invite. A loaded value whose `held` is `nil` means the server holds none.
    public private(set) var invite = Loadable<HeldInvite>()

    private let endpoints: CoachEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = CoachEndpoints(session: session)
    }

    /// Loads the held invite. Call it again to refresh.
    public func load() async {
        let ticket = invite.begin()
        do {
            invite.succeed(try await endpoints.heldInvite(), for: ticket)
        } catch {
            invite.fail(error, for: ticket)
        }
    }
}
