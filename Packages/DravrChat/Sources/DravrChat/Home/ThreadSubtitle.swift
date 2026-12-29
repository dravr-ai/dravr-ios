// ABOUTME: Decides the line under a thread's title: a room's coach and agent or its size, or the agent the title does not name.
// ABOUTME: A pure rule over the address and the roster read so far; the screen words the answer from the catalogue.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The line under a thread's title in its header.
///
/// A room with a human coach names the two voices a member hears, the coach and the agent (the
/// canvas's "Marc, coach · Dravr, agent"); any other room names how many people are in it
/// (canvas J1, D3, G1). The reader's own thread is titled with the product's name, which its agent
/// speaks as (``AgentNaming``), so its line names the agent that leads it (``ThreadLead``), and it
/// has none until the server says which. Any other thread with
/// one agent names the agent, unless the title already is the agent's name, when it only says the
/// name is an agent's.
///
/// ```swift
/// let subtitle = ThreadSubtitle(
///     address: address, agentName: agentName, memberCount: store.members.count,
///     coachName: group?.coachDisplayName)
/// ```
public enum ThreadSubtitle: Equatable, Sendable {
    /// The reader's own thread: the agent that leads it.
    case lead(name: String)
    /// A room with a human coach: the coach and the agent.
    case coachAndAgent(coach: String, agent: String)
    /// A room with this many members.
    case members(count: Int)
    /// A thread whose agent goes by a name the title does not give.
    case agent(name: String)
    /// A thread titled with its agent's own name: only the role is left to say.
    case agentRole

    /// The subtitle of a thread, or `nil` for the reader's own thread while no agent is known to
    /// lead it. A room whose roster has not been read yet names its agent until the count is known.
    ///
    /// - Parameters:
    ///   - address: the thread.
    ///   - agentName: the name its agent goes by.
    ///   - memberCount: how many people its room roster holds so far.
    ///   - coachName: the room's human coach, from `GET /api/groups/{id}`; `nil` for a thread that
    ///     is not a room, a room without one, or before its group is read.
    ///   - leadName: the agent that leads the reader's own thread; no other thread reads it.
    public init?(
        address: ThreadAddress, agentName: String, memberCount: Int, coachName: String? = nil, leadName: String? = nil
    ) {
        if address.isCallersOwn {
            guard let leadName, !leadName.isEmpty else {
                return nil
            }
            self = .lead(name: leadName)
        } else if address.isRoom, let coachName, !coachName.isEmpty {
            self = .coachAndAgent(coach: coachName, agent: agentName)
        } else if address.isRoom, memberCount > 0 {
            self = .members(count: memberCount)
        } else if Self.sameName(address.title, agentName) {
            self = .agentRole
        } else {
            self = .agent(name: agentName)
        }
    }

    private static func sameName(_ title: String, _ agentName: String) -> Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(agentName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }
}
