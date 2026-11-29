// ABOUTME: A category's quiet hours as the screen edits them: two times of day, read from and written as HH:MM.
// ABOUTME: A value the server cannot read reads back as no quiet hours, so this reads it the same way.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One end of a quiet-hours window: an hour and a minute.
public struct TimeOfDay: Equatable, Sendable {
    /// The hour, 0 to 23.
    public let hour: Int
    /// The minute, 0 to 59.
    public let minute: Int

    /// Creates a time; `nil` outside a day's hours and minutes.
    public init?(hour: Int, minute: Int) {
        guard Self.hours.contains(hour), Self.minutes.contains(minute) else {
            return nil
        }
        self.init(checkedHour: hour, minute: minute)
    }

    /// Creates a time this file's constants know to be in range.
    fileprivate init(checkedHour hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    /// Reads `HH:MM`; `nil` for anything else.
    public init?(wire: String) {
        let parts = wire.split(separator: Self.separator, omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ $0.count == Self.fieldWidth }),
            let hour = Int(parts[0]), let minute = Int(parts[1])
        else {
            return nil
        }
        self.init(hour: hour, minute: minute)
    }

    /// The time as the server stores it, `HH:MM`.
    public var wire: String {
        Self.padded(hour) + String(Self.separator) + Self.padded(minute)
    }

    private static let hours = 0...23
    private static let minutes = 0...59
    private static let separator: Character = ":"
    private static let fieldWidth = 2

    private static func padded(_ value: Int) -> String {
        let digits = String(value)
        return String(repeating: "0", count: max(0, fieldWidth - digits.count)) + digits
    }
}

/// The quiet hours of one category's preference.
public enum QuietHours {
    /// Where a window starts when the person turns quiet hours on: the evening.
    public static let defaultStart = TimeOfDay(checkedHour: 22, minute: 0)
    /// Where it ends: the next morning.
    public static let defaultEnd = TimeOfDay(checkedHour: 7, minute: 0)

    /// The window `preference` holds; `nil` when it holds none or one the server cannot read.
    public static func window(of preference: NotificationPreference) -> (start: TimeOfDay, end: TimeOfDay)? {
        guard let start = preference.quietHoursStart.flatMap(TimeOfDay.init(wire:)),
            let end = preference.quietHoursEnd.flatMap(TimeOfDay.init(wire:))
        else {
            return nil
        }
        return (start, end)
    }

    /// `preference` with the window `start`–`end` read in `timezone`, or with no window when
    /// either end is `nil`. Every other member is kept, because the server stores the whole row.
    public static func setting(
        _ preference: NotificationPreference, start: TimeOfDay?, end: TimeOfDay?, timezone: String
    ) -> NotificationPreference {
        var changed = preference
        if let start, let end {
            changed.quietHoursStart = start.wire
            changed.quietHoursEnd = end.wire
            changed.timezone = timezone
        } else {
            changed.quietHoursStart = nil
            changed.quietHoursEnd = nil
        }
        return changed
    }
}
