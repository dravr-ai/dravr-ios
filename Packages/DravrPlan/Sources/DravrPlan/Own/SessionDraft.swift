// ABOUTME: What the athlete types over one session of their plan: its title, its length and its intensity.
// ABOUTME: Says whether it can be saved and the day it saves as; the session's sport and steps are kept as they are.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The athlete's words over one session, before they save them.
///
/// ```swift
/// @State private var draft = SessionDraft(day)
/// if let written = draft.written { await model.write(written, over: day) }
/// ```
public struct SessionDraft: Equatable, Sendable {
    /// The session's title.
    public var title: String
    /// Its length in minutes, as typed.
    public var minutes: String
    /// Its intensity.
    public var intensity: String
    private let session: PlanDay

    /// Starts from `session` as the plan holds it.
    public init(_ session: PlanDay) {
        self.session = session
        title = session.workout
        minutes = session.durationMinutes.map(String.init) ?? ""
        intensity = session.intensity
    }

    /// Whether the length can be typed. A session with steps is as long as its steps.
    public var statesLength: Bool {
        session.steps.isEmpty
    }

    /// Whether anything differs from the session.
    public var isChanged: Bool {
        self != Self(session)
    }

    /// The day the draft saves as; `nil` when nothing changed, the title is blank or the length is not a
    /// whole number of minutes above zero.
    public var written: HandWrittenDay? {
        let title = title.trimmingSpaces
        let length = Int(minutes.trimmingSpaces)
        guard isChanged, !title.isEmpty else {
            return nil
        }
        if statesLength {
            guard let length, length > 0 else {
                return nil
            }
        }
        return .session(
            sport: session.sport, workout: title, durationMinutes: statesLength ? length : nil,
            intensity: intensity.trimmingSpaces, steps: session.steps)
    }
}

extension String {
    /// The text without the spaces around it.
    fileprivate var trimmingSpaces: String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
