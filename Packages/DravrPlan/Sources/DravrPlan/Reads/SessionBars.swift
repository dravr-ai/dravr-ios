// ABOUTME: A session's steps as the bars of its structure chart: each step's length, and which of them are the work.
// ABOUTME: Pure geometry from the steps the server sent; the plan's figures and zones are shown as words, never re-derived.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One bar of a session's structure chart.
public struct SessionBar: Equatable, Sendable {
    /// How long the step lasts, in seconds; always above zero.
    public let seconds: Int
    /// Whether the bar is the work of the session, drawn tall in the accent, rather than the ease
    /// around it, drawn short and muted.
    public let isWork: Bool

    /// Creates a bar.
    public init(seconds: Int, isWork: Bool) {
        self.seconds = seconds
        self.isWork = isWork
    }
}

extension SessionStructure {
    /// The bars of a session's chart, in the order it is done, every repetition drawn.
    ///
    /// A step with no duration (set by distance alone) has no length to draw, so it has no bar. In a
    /// session that holds a set, the first step of each set is the work and everything else is the
    /// ease around it, which is how a set of intervals reads: the effort, then its recovery. A
    /// session with no set is steady, so every step is work. Whether a step is hard is the plan's
    /// word (its zone, its note), which the steps list under the chart shows.
    public static func bars(_ steps: [PlanStep]) -> [SessionBar] {
        let blocks = blocks(steps)
        let hasSet = blocks.contains { block in
            if case .set = block {
                return true
            }
            return false
        }
        var bars: [SessionBar] = []
        for block in blocks {
            switch block {
            case .single(let step):
                bars.append(contentsOf: Self.bar(of: step, isWork: !hasSet))
            case .set(let repeats, let steps):
                for _ in 0..<max(repeats, 1) {
                    for (index, step) in steps.enumerated() {
                        bars.append(contentsOf: Self.bar(of: step, isWork: index == 0))
                    }
                }
            }
        }
        return bars
    }

    private static func bar(of step: PlanStep, isWork: Bool) -> [SessionBar] {
        step.durationSeconds > 0 ? [SessionBar(seconds: step.durationSeconds, isWork: isWork)] : []
    }
}
