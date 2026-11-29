// ABOUTME: The groups the signed-in person is a live member of, each with its human coach, and the model that reads them.
// ABOUTME: Mirrors `MemberGroupsResponse` of dravr-platform `crates/pierre-routes-groups/src/member_groups.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// One group the person is a live member of, as `GET /api/groups/mine` lists it.
///
/// The answer also carries the person's role in the group; nothing in the app reads it, so it is
/// not decoded.
public struct MemberGroup: Decodable, Equatable, Identifiable, Sendable {
    /// The group's id.
    public let id: String
    /// The group's name.
    public let name: String
    /// The human coach's user id; `nil` when the group has no coach.
    public let coachUserID: String?
    /// The human coach's display name, else their email; `nil` when the group has no coach or the
    /// coach's account no longer exists.
    public let coachDisplayName: String?

    /// Creates a group as the server lists it.
    public init(id: String, name: String, coachUserID: String?, coachDisplayName: String?) {
        self.id = id
        self.name = name
        self.coachUserID = coachUserID
        self.coachDisplayName = coachDisplayName
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case coachUserID = "coach_user_id"
        case coachDisplayName = "coach_display_name"
    }

    /// The coach's name as the person's settings show it, when this group has a named human coach
    /// who is not the person reading: a coach reads their own group as its coach, not as someone
    /// coached.
    public func coachName(viewerID: String) -> String? {
        CoachNaming.name(coachID: coachUserID, displayName: coachDisplayName, viewerID: viewerID)
    }
}

/// The one rule for naming a group's human coach in the person's settings.
enum CoachNaming {
    /// `displayName` when the group has a coach who is not `viewerID`, else `nil`.
    static func name(coachID: String?, displayName: String?, viewerID: String) -> String? {
        guard let coachID, coachID != viewerID else {
            return nil
        }
        return displayName
    }
}

/// The body of `GET /api/groups/mine`.
public struct MemberGroups: Decodable, Equatable, Sendable {
    /// The groups, most recently updated first. Empty for a person in no group.
    public let groups: [MemberGroup]

    /// Creates the list.
    public init(groups: [MemberGroup]) {
        self.groups = groups
    }

    /// The groups whose human coach settings names for `viewerID`, in the server's order, each
    /// with that name.
    public func coached(viewerID: String) -> [(group: MemberGroup, coach: String)] {
        groups.compactMap { group in group.coachName(viewerID: viewerID).map { (group, $0) } }
    }
}

/// The person's groups, for the coach section of Settings.
///
/// ```swift
/// @State private var groups = MemberGroupsModel(session: session)
/// ...
/// .task { await groups.load() }
/// ```
@MainActor
@Observable
public final class MemberGroupsModel {
    /// The groups the person is a live member of.
    public private(set) var groups = Loadable<MemberGroups>()

    private let endpoints: CoachEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = CoachEndpoints(session: session)
    }

    /// Loads the groups. Call it again to refresh.
    public func load() async {
        let ticket = groups.begin()
        do {
            groups.succeed(try await endpoints.memberGroups(), for: ticket)
        } catch {
            groups.fail(error, for: ticket)
        }
    }
}
