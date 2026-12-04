// ABOUTME: The observable count behind the coach's Athlètes badge: the athletes whose room words the coach has not read.
// ABOUTME: Read from GET /api/coach/unread on appear, on foreground and on each return from a room; never recounted here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What the Athlètes tab badges, and which room a tap on an unread athlete opens.
///
/// ```swift
/// @State private var unread = app.makeCoachUnreadModel()
/// Tab(...) { ... }.badge(unread.badge)
/// .task { await unread.load() }
/// ```
@MainActor
@Observable
public final class CoachUnreadModel {
    /// The server's last answer. A read that fails keeps the answer before it: the badge stays
    /// what the server last said rather than vanishing on a dropped connection.
    public private(set) var unread = Loadable<CoachUnread>()

    private let endpoints: CoachDeskEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = CoachDeskEndpoints(session: session)
    }

    /// How many athletes have unread room words, as the server counts them; 0 before it answers.
    public var badge: Int {
        unread.value?.unreadAthletes ?? 0
    }

    /// The room holding `athleteUserID`'s unread words, or `nil` when the server counts none.
    public func groupID(of athleteUserID: String) -> String? {
        unread.value?.groupID(of: athleteUserID)
    }

    /// Reads the count. Call it again to refresh.
    public func load() async {
        let ticket = unread.begin()
        do {
            unread.succeed(try await endpoints.unread(), for: ticket)
        } catch {
            unread.fail(error, for: ticket)
        }
    }
}
