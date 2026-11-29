// ABOUTME: Words for the plan's days, spans, durations and distances in the reader's locale.
// ABOUTME: A civil date is formatted in UTC from its own midnight, so the device's zone can never move it to another day.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Formats the plan's dates and figures.
///
/// A ``CivilDate`` has no zone. Formatting it through `Date` needs one, and the device's would
/// turn Saturday the 28th into Friday the 27th anywhere west of the zone the instant was made
/// in. So each date becomes the instant of its own midnight in UTC, and is formatted in UTC:
/// the weekday and the day it names are the server's, wherever the phone is.
///
/// ```swift
/// PlanFormat.date(today, .dateTime.weekday(.abbreviated), locale: locale)    // "Sat"
/// PlanFormat.span(snapshot.weekSpan, locale: locale)                          // "Nov 23 – 29"
/// PlanFormat.duration(seconds: 5_400, locale: locale)                         // "1h 30m"
/// ```
public enum PlanFormat {
    /// `date` in `style`, in `locale`, on the Gregorian calendar.
    public static func date(_ date: CivilDate, _ style: Date.FormatStyle, locale: Locale) -> String {
        var style = style
        style.locale = locale
        style.calendar = calendar
        style.timeZone = utc
        return date.utcMidnight.formatted(style)
    }

    /// The days of `span` as a short range: the day and abbreviated month of each end, the year
    /// left out, in `locale`'s own order ("Nov 23 – 29", "23–29 nov.").
    public static func span(_ span: CalendarSpan, locale: Locale) -> String {
        let style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: utc)
            .day().month(.abbreviated)
        return (span.first.utcMidnight..<span.last.utcMidnight).formatted(style)
    }

    /// A planned or recorded length in hours and minutes, in `locale`'s narrow form ("1h 30m").
    /// A length under a minute keeps its seconds, so a short step never reads as zero.
    public static func duration(seconds: Int, locale: Locale) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> =
            seconds < secondsPerMinute ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(seconds).formatted(
            .units(allowed: units, width: .narrow, maximumUnitCount: units.count).locale(locale))
    }

    /// A distance in the unit `locale` uses on the road, abbreviated ("5 km", "3.1 mi").
    public static func distance(meters: Double, locale: Locale) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road).locale(locale))
    }

    private static let utc = TimeZone.gmt
    private static let secondsPerMinute = 60

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar
    }
}
