// ABOUTME: The choices the routine settings offer and how each reads back: check-in cadences, the brief's hours and last run.
// ABOUTME: Pure readings of what the server stored, so the screens word them and never decide them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The check-in choices, in the order a settings screen lists them.
public enum CheckInChoice {
    /// The cadences the person picks from: every day first, never last.
    public static let options: [CheckInCadence] = [.daily, .threePerWeek, .weekly, .off]

    /// The cadence the routine runs on. A person who never chose one is never checked in on,
    /// which is what `off` says.
    public static func selected(_ preference: CheckInPreference) -> CheckInCadence {
        preference.cadence ?? .off
    }

    /// The local hour a due check-in goes out from, as a time of day, for a cadence that runs;
    /// `nil` while it is off or the server named a cadence this build does not list.
    public static func hour(of preference: CheckInPreference) -> DateComponents? {
        let cadence = selected(preference)
        guard cadence != .off, options.contains(cadence) else {
            return nil
        }
        return DateComponents(hour: preference.localHour, minute: 0)
    }
}

/// How the brief's last run ended, as its settings line says it.
public enum BriefRunLine: Equatable, Sendable {
    /// It has not run yet.
    case never
    /// It ran at `when` and ended as `outcome`.
    case ran(BriefRunOutcome, when: Date)

    /// The line of `brief`; `nil` when the last run ended in an outcome this build does not know.
    public init?(_ brief: CoachBrief) {
        guard let run = brief.lastRun else {
            self = .never
            return
        }
        guard let outcome = BriefRunOutcome(run.outcome) else {
            return nil
        }
        self = .ran(outcome, when: run.ranAt)
    }
}

/// The outcomes a brief's last run can be worded with.
public enum BriefRunOutcome: Equatable, Sendable {
    /// It sent its post.
    case posted
    /// There was nothing to say.
    case empty
    /// A gate held it back.
    case held
    /// It did not run.
    case skipped
    /// The verifier withheld its post.
    case withheld

    init?(_ outcome: RoutineOutcome) {
        switch outcome {
        case .posted: self = .posted
        case .empty: self = .empty
        case .held: self = .held
        case .skipped: self = .skipped
        case .withheld: self = .withheld
        default: return nil
        }
    }
}

/// Which day a past moment fell on, seen from now: what decides "today at", "yesterday at" or a date.
public enum RelativeDay: Equatable, Sendable {
    /// The same calendar day as now.
    case today
    /// The calendar day before.
    case yesterday
    /// Any earlier day, or a moment the clock places after now.
    case other

    /// The day `date` fell on, read in `calendar` (its time zone included) from `now`.
    public init(_ date: Date, now: Date, calendar: Calendar) {
        if calendar.isDate(date, inSameDayAs: now) {
            self = .today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        {
            self = .yesterday
        } else {
            self = .other
        }
    }
}

extension CoachBrief {
    /// The coach-local whole hours the brief may post at; the server refuses any other.
    public static let hours = 5...23

    /// Whether the brief posts at its hour.
    public var isActive: Bool { state == .active }
}
