// ABOUTME: Where the check-in of the day Today shows stands: waiting for the athlete, answered, or answered and not sent.
// ABOUTME: Read from the check-in's own state, since GET /api/me/today lists the check-in a cadence asks and never its answer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The check-in of the day Today shows, as the check-in's own read and the answer waiting on this
/// phone say it.
///
/// The Today read lists the check-in the athlete's cadence asks on the day, at the hour it is due
/// from, and says nothing of its answer; `DravrChat`'s check-in store holds that. This is the one
/// value the store hands Today, so the timeline row and the strip never read the store's parts
/// apart.
public enum TodayCheckIn: Equatable, Sendable {
    /// Not answered yet, and the athlete can answer it now.
    case waiting
    /// Answered on this phone, `given` then, and kept until the network lets it go; the athlete
    /// can still change it.
    case unsent(given: Date)
    /// Answered, `given` then, here or on a chat app. `changeableUntil` is when the window to change
    /// it closes, while it is open; `nil` once it has closed, or for an answer given on a chat app.
    case answered(given: Date, changeableUntil: Date?)
}
