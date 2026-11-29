// ABOUTME: What a running turn is doing, read from its progress: the steps it has taken and the step it is on now.
// ABOUTME: The same rules as turn-trail.ts on the web; a step's words are the key the server sent, never a tool name.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// A running turn as the steps it has taken and the line its indicator shows.
///
/// What a tool call does for the athlete is the server's to say: each tool progress frame carries
/// its step key, from one table on the server. No client maps a tool name to a step, so a frame
/// that names none, or names a key outside the step namespace, reads as the generic
/// ``Key/lookingUp``. The rules are those of `packages/chat-utils/src/turn-trail.ts` in
/// dravr-platform.
///
/// ```swift
/// let trail = TurnTrail(progress: reply.progress, hasProse: !reply.text.isEmpty)
/// statusLine(trail.currentKey)
/// ```
public struct TurnTrail: Equatable, Sendable {
    /// The catalogue keys of the turn's own phases, and of the step a tool call reads as when its
    /// frame names none the client can use.
    public enum Key {
        /// The namespace every step key lives in.
        public static let namespace = "chat.turn.step."
        /// The model is working between tool calls, or before the first.
        public static let thinking = "chat.turn.step.thinking"
        /// The server is reading the question and building the prompt.
        public static let readingQuestion = "chat.turn.step.readingQuestion"
        /// The reply's first words have arrived.
        public static let writing = "chat.turn.step.writing"
        /// A tool call whose frame names no usable step.
        public static let lookingUp = "chat.turn.step.lookingUp"
    }

    /// What the turn is doing when no tool call runs.
    public enum Phase: Equatable, Sendable {
        /// The question is being read.
        case readingQuestion
        /// The model is working.
        case thinking
        /// The reply is being written.
        case writing

        /// The phase's catalogue key.
        public var key: String {
            switch self {
            case .readingQuestion: Key.readingQuestion
            case .thinking: Key.thinking
            case .writing: Key.writing
            }
        }
    }

    /// One tool call the turn made.
    public struct Step: Equatable, Identifiable, Sendable {
        /// The call's id; unique within the turn.
        public let id: String
        /// What the step does, as a catalogue key in the step namespace.
        public let key: String
        /// Whether the call has finished, however it ended.
        public let isDone: Bool
    }

    /// A turn runs this long before its indicator shows the time it has taken.
    public static let elapsedShownAfter: TimeInterval = 10
    /// A turn runs this long before its indicator says the athlete may leave.
    public static let safeToLeaveAfter: TimeInterval = 45

    /// The stage in which the server reads the question and builds the prompt.
    static let promptAssemblyStage = "prompt_assembly"
    /// The tool states that mean a call has not finished yet.
    static let runningStates: Set<String> = ["Pending", TurnProgress.toolInProgress]

    /// The tool calls, in the order they started. A call that never ran is not among them.
    public let steps: [Step]
    /// What the turn is doing when no tool call runs.
    public let phase: Phase

    /// Reads a turn's progress, each stage and tool call at its latest state in the order they
    /// first appeared, and whether any of the reply's words have arrived.
    public init(progress: [TurnProgress], hasProse: Bool) {
        steps = progress.compactMap { update in
            guard update.kind == .tool, update.status != TurnProgress.toolNotRun else {
                return nil
            }
            return Step(
                id: update.id, key: Self.stepKey(update.step), isDone: !Self.runningStates.contains(update.status))
        }
        if hasProse {
            phase = .writing
        } else if !steps.isEmpty {
            // A tool call means the question has been read; between calls the model is thinking.
            phase = .thinking
        } else if progress.contains(where: {
            $0.kind == .stage && $0.id == Self.promptAssemblyStage && $0.status == TurnProgress.stageStarted
        }) {
            phase = .readingQuestion
        } else {
            phase = .thinking
        }
    }

    /// The key the indicator names now: the newest tool call still running, else the phase.
    public var currentKey: String {
        steps.last { !$0.isDone }?.key ?? phase.key
    }

    /// The step key a frame's `step` reads as: itself when it is in the step namespace, else the
    /// generic one. A key the catalogue lacks is the caller's to replace with ``Key/lookingUp``.
    public static func stepKey(_ step: String?) -> String {
        guard let step, step.hasPrefix(Key.namespace), step.count > Key.namespace.count else {
            return Key.lookingUp
        }
        return step
    }

    /// The time a turn has run, split for the elapsed line, or `nil` while it is too young to show.
    public static func elapsed(since start: Date, now: Date) -> Elapsed? {
        let seconds = Int(now.timeIntervalSince(start))
        guard TimeInterval(seconds) >= elapsedShownAfter else {
            return nil
        }
        return Elapsed(totalSeconds: seconds)
    }

    /// Whether a turn has run long enough to tell the athlete they may leave.
    public static func isSafeToLeave(since start: Date, now: Date) -> Bool {
        now.timeIntervalSince(start) >= safeToLeaveAfter
    }
}

/// How long a turn has run, in the units its line names.
public enum Elapsed: Equatable, Sendable {
    /// Under a minute.
    case seconds(Int)
    /// Under an hour.
    case minutes(Int, seconds: Int)
    /// An hour or more.
    case hours(Int, minutes: Int)

    private static let perMinute = 60
    private static let perHour = 3_600

    /// Splits `totalSeconds` into the largest unit and the one under it.
    public init(totalSeconds: Int) {
        let total = max(totalSeconds, 0)
        if total >= Self.perHour {
            self = .hours(total / Self.perHour, minutes: total % Self.perHour / Self.perMinute)
        } else if total >= Self.perMinute {
            self = .minutes(total / Self.perMinute, seconds: total % Self.perMinute)
        } else {
            self = .seconds(total)
        }
    }
}
