// ABOUTME: Splits a thread's lines into what the room reads and the runs of a coach's private lane, drawn apart.
// ABOUTME: A private run is a maximal run of private entries; a day separator or a rule ends it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A stretch of a thread's lines that one audience reads.
public enum ThreadSegment: Equatable, Identifiable, Sendable {
    /// Lines the room reads, or lines of a thread with no private lane.
    case shared([ThreadItem])
    /// A run of the coach's private lane: the coach and the agent read it, the athlete never does.
    case privateLane([ThreadItem])

    /// The segment's lines.
    public var items: [ThreadItem] {
        switch self {
        case .shared(let items), .privateLane(let items): items
        }
    }

    /// The id of the segment's first line, stable while that line stays first.
    public var id: String {
        let prefix =
            switch self {
            case .shared: "shared-"
            case .privateLane: "private-"
            }
        return prefix + (items.first?.id ?? "")
    }
}

extension ThreadTimeline {
    /// `items` cut into segments, in order: each maximal run of private entries is one
    /// ``ThreadSegment/privateLane(_:)``, and everything between them one ``ThreadSegment/shared(_:)``.
    /// A day separator or a rule belongs to the room's side, so it ends a private run: the next
    /// private entry opens a new run, which names its audience again.
    public static func segments(_ items: [ThreadItem]) -> [ThreadSegment] {
        var segments: [ThreadSegment] = []
        var run: [ThreadItem] = []
        var runIsPrivate = false
        for item in items {
            let isPrivate: Bool =
                if case .entry(let entry) = item { entry.row.audience == .privateLane } else { false }
            if !run.isEmpty, isPrivate != runIsPrivate {
                segments.append(runIsPrivate ? .privateLane(run) : .shared(run))
                run = []
            }
            runIsPrivate = isPrivate
            run.append(item)
        }
        if !run.isEmpty {
            segments.append(runIsPrivate ? .privateLane(run) : .shared(run))
        }
        return segments
    }
}
