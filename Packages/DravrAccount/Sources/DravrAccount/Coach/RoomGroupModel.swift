// ABOUTME: The observable group behind one room: its name, its agent's title and its human coach, read once per room.
// ABOUTME: A room's header and its rows read it to name the coach and the agent; a failure leaves them unnamed.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// The group a room belongs to, as `GET /api/groups/{id}` answers it.
///
/// It reads the group alone. ``CoachRelationshipModel`` reads the group with the member's
/// sharing and consents, which a "my coach" screen needs and a room's header does not: it would
/// cost two more requests each time a room opens.
///
/// ```swift
/// @State private var group = RoomGroupModel(session: session, groupID: address.groupID)
/// ...
/// .task { await group.load() }
/// ```
@MainActor
@Observable
public final class RoomGroupModel {
    /// The group this model reads.
    public let groupID: String
    /// The group.
    public private(set) var group = Loadable<CoachedGroup>()

    private let endpoints: CoachEndpoints

    /// Creates the model for one group over the signed-in session.
    public init(session: SessionManager, groupID: String) {
        self.groupID = groupID
        self.endpoints = CoachEndpoints(session: session)
    }

    /// Loads the group. Call it again to refresh.
    public func load() async {
        let ticket = group.begin()
        do {
            group.succeed(try await endpoints.group(groupID), for: ticket)
        } catch {
            group.fail(error, for: ticket)
        }
    }
}
