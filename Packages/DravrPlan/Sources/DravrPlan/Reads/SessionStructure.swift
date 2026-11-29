// ABOUTME: A session's steps read as the blocks a person does: single steps, and sets repeated a number of times.
// ABOUTME: Also the session's planned length: the stored minutes, else the steps' total as the server sums them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One block of a session: a step done once, or a set of steps done in order several times.
public enum SessionBlock: Equatable, Sendable {
    /// A step done once.
    case single(PlanStep)
    /// Steps done in order, `repeats` times: 3 x (8 min on, 4 min off) is one set of two steps.
    case set(repeats: Int, steps: [PlanStep])
}

/// Reads a session's structure.
///
/// The server sends the steps flat and marks a set by repetition alone: consecutive steps with the
/// same ``PlanStep/repeatCount`` above 1 and the same ``PlanStep/repeatGroup`` are one set
/// (dravr-cageux `WorkoutStep`). This puts them back together so a set is shown once with its
/// count, the way the person will run it, instead of as the flat list it travels as.
///
/// ```swift
/// SessionStructure.blocks(day.steps)    // [.single(warm-up), .set(repeats: 3, steps: [on, off]), .single(cool-down)]
/// ```
public enum SessionStructure {
    /// The steps grouped into blocks, in order.
    public static func blocks(_ steps: [PlanStep]) -> [SessionBlock] {
        var blocks: [SessionBlock] = []
        var index = steps.startIndex
        while index < steps.endIndex {
            let first = steps[index]
            guard first.repeatCount > 1 else {
                blocks.append(.single(first))
                index += 1
                continue
            }
            let end =
                steps[index...].firstIndex {
                    $0.repeatCount != first.repeatCount || $0.repeatGroup != first.repeatGroup
                } ?? steps.endIndex
            blocks.append(.set(repeats: first.repeatCount, steps: Array(steps[index..<end])))
            index = end
        }
        return blocks
    }

    /// The steps' total time in seconds, every repetition counted: the sum of each step's duration
    /// times its repeat count, which is dravr-cageux `WorkoutStep::total_seconds`. A step set by
    /// distance alone adds nothing.
    public static func totalSeconds(_ steps: [PlanStep]) -> Int {
        steps.reduce(0) { total, step in total + max(step.durationSeconds, 0) * max(step.repeatCount, 1) }
    }
}

extension PlanDay {
    /// How long the session is planned to take, in seconds, or `nil` when the day says neither.
    ///
    /// The stored ``durationMinutes`` comes first: it is the value the plan's author set and the
    /// one every other client shows. The card does not carry the steps' total, so a day saved
    /// with steps and no minutes is given the steps' total, summed as the server sums it.
    public var plannedSeconds: Int? {
        if let durationMinutes {
            return durationMinutes * Self.secondsPerMinute
        }
        let total = SessionStructure.totalSeconds(steps)
        return total > 0 ? total : nil
    }

    /// The session's structure as blocks; empty when the day carries no steps.
    public var blocks: [SessionBlock] {
        SessionStructure.blocks(steps)
    }

    private static let secondsPerMinute = 60
}
