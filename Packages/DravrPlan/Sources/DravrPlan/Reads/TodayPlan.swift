// ABOUTME: What Today says about the day shown: no plan, a day the plan says nothing about, rest, or sessions.
// ABOUTME: Read from the server's own flags, so the strip and the sheet never confuse a rest day with a gap.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The planned side of the day Today shows.
///
/// The server sends `has_plan`, `rest_day` and the sessions, and this reads them as the one
/// answer three surfaces share. The three that a person must never confuse stay apart: a day the
/// plan keeps free, a day it says nothing about, and an athlete with no plan at all.
public enum TodayPlan: Equatable, Sendable {
    /// The athlete has no active plan.
    case noPlan
    /// The plan says nothing about the day. Never shown as rest, because the plan did not say rest.
    case nothingPlanned
    /// The plan keeps the day free.
    case rest
    /// The day's sessions in the plan's order; never empty.
    case sessions([TodaySession])
}

extension TodayResponse {
    /// What the plan holds on the day shown.
    public var plan: TodayPlan {
        guard hasPlan else {
            return .noPlan
        }
        if !sessions.isEmpty {
            return .sessions(sessions)
        }
        return isRestDay ? .rest : .nothingPlanned
    }

    /// The session the timeline entry at `position` stands for.
    public func session(at position: Int) -> TodaySession? {
        sessions.first { $0.position == position }
    }

    /// Whether the day shown is tomorrow, which the server picks from the evening on.
    public var showsTomorrow: Bool {
        day.shows == .tomorrow
    }
}
