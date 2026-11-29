// ABOUTME: A calendar day with no time and no zone, as the server writes one: `YYYY-MM-DD`.
// ABOUTME: Day arithmetic is a pure day count, so a daylight-saving change never moves or resizes a day.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// A day on the proleptic Gregorian calendar, between 0001-01-01 and 9999-12-31.
///
/// The server places every planned session and every recorded activity on the athlete's own
/// civil day and sends it as `YYYY-MM-DD`. This type reads and writes exactly that, and counts
/// days without a `Calendar`: a civil date has no zone, so arithmetic on it must not depend on
/// the zone the device happens to be in.
///
/// ```swift
/// let today = try #require(CivilDate("2026-11-27"))
/// today.mondayOfWeek        // 2026-11-23
/// today.adding(days: 1)     // 2026-11-28
/// ```
public struct CivilDate: Hashable, Sendable {
    /// The year, 1 to 9999.
    public let year: Int
    /// The month, 1 to 12.
    public let month: Int
    /// The day of the month, from 1.
    public let day: Int

    /// The first day the type represents.
    public static let earliest = Self(uncheckedYear: Gregorian.firstYear, month: 1, day: 1)
    /// The last day the type represents.
    public static let latest = Self(
        uncheckedYear: Gregorian.lastYear, month: Gregorian.monthsPerYear, day: Gregorian.daysInDecember)

    /// Creates a date, or `nil` when the three numbers do not name a day on the calendar.
    public init?(year: Int, month: Int, day: Int) {
        guard (Gregorian.firstYear...Gregorian.lastYear).contains(year),
            (1...Gregorian.monthsPerYear).contains(month),
            (1...Gregorian.daysIn(month: month, year: year)).contains(day)
        else {
            return nil
        }
        self.init(uncheckedYear: year, month: month, day: day)
    }

    /// Reads a date written as `YYYY-MM-DD`, or `nil` for any other text or a day that does not
    /// exist (`2026-02-30`).
    public init?(_ text: String) {
        let bytes = Array(text.utf8)
        guard bytes.count == WireFormat.length,
            bytes[WireFormat.firstSeparator] == WireFormat.separator,
            bytes[WireFormat.secondSeparator] == WireFormat.separator,
            let year = WireFormat.number(bytes[WireFormat.yearDigits]),
            let month = WireFormat.number(bytes[WireFormat.monthDigits]),
            let day = WireFormat.number(bytes[WireFormat.dayDigits])
        else {
            return nil
        }
        self.init(year: year, month: month, day: day)
    }

    /// The civil day `instant` falls on in `timeZone`.
    ///
    /// An instant outside the representable years reads as ``earliest`` or ``latest``.
    public init(_ instant: Date, in timeZone: TimeZone) {
        let localSeconds = instant.timeIntervalSince1970.rounded(.down) + Double(timeZone.secondsFromGMT(for: instant))
        let dayCount = (localSeconds / Double(Gregorian.secondsPerDay)).rounded(.down)
        guard !dayCount.isNaN else {
            // An instant that is not a number is on no day; the earliest day is the defined answer.
            self = Self.earliest
            return
        }
        // A count too large for an integer is far outside the calendar on the same side.
        let bounded = min(max(dayCount, Double(Self.earliest.dayNumber)), Double(Self.latest.dayNumber))
        self.init(dayNumber: Int(bounded))
    }

    /// The date `days` after this one, or before it when `days` is negative.
    ///
    /// The result stops at ``earliest`` and ``latest``.
    public func adding(days: Int) -> Self {
        let (sum, overflowed) = dayNumber.addingReportingOverflow(days)
        if overflowed {
            return days < 0 ? Self.earliest : Self.latest
        }
        return Self(dayNumber: sum)
    }

    /// How many days `other` is after this date; negative when it is before.
    public func days(until other: Self) -> Int {
        other.dayNumber - dayNumber
    }

    /// The Monday of the week this date falls in: the `week_start` a plan week carries and the
    /// first cell of a Monday-to-Sunday strip.
    public var mondayOfWeek: Self {
        adding(days: -daysSinceMonday)
    }

    /// The instant this day starts at in `timeZone`: its midnight, or the first instant of the day
    /// where a daylight-saving change skips midnight.
    public func start(in timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // Noon of the day in the zone is inside the day whatever the zone's offset, so the
        // calendar's start of that instant's day is this day's start.
        let noonUTC = utcMidnight.addingTimeInterval(TimeInterval(Gregorian.secondsPerDay / 2))
        let noonThere = noonUTC.addingTimeInterval(-TimeInterval(timeZone.secondsFromGMT(for: noonUTC)))
        return calendar.startOfDay(for: noonThere)
    }

    /// Days since 1970-01-01, negative before it.
    var dayNumber: Int {
        Gregorian.dayNumber(year: year, month: month, day: day)
    }

    /// The instant the day starts at in UTC. It is a carrier for formatting the date in UTC, never
    /// a moment of the athlete's day, which starts in the zone stored on their account.
    var utcMidnight: Date {
        Date(timeIntervalSince1970: TimeInterval(dayNumber) * TimeInterval(Gregorian.secondsPerDay))
    }

    /// 0 on a Monday through 6 on a Sunday.
    private var daysSinceMonday: Int {
        let shifted = (dayNumber + Gregorian.epochDaysSinceMonday) % Gregorian.daysPerWeek
        return shifted < 0 ? shifted + Gregorian.daysPerWeek : shifted
    }

    private init(uncheckedYear year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The date `dayNumber` days after 1970-01-01, held inside the representable years.
    private init(dayNumber: Int) {
        let bounded = min(max(dayNumber, Self.earliest.dayNumber), Self.latest.dayNumber)
        let civil = Gregorian.civil(dayNumber: bounded)
        self.init(uncheckedYear: civil.year, month: civil.month, day: civil.day)
    }
}

extension CivilDate: Comparable {
    /// Whether `lhs` is an earlier day than `rhs`.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

extension CivilDate: CustomStringConvertible {
    /// The date as the server writes it, `YYYY-MM-DD`.
    public var description: String {
        "\(WireFormat.padded(year, to: WireFormat.yearWidth))-\(WireFormat.padded(month, to: WireFormat.fieldWidth))"
            + "-\(WireFormat.padded(day, to: WireFormat.fieldWidth))"
    }
}

extension CivilDate: Codable {
    /// Decodes a `YYYY-MM-DD` string.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let date = Self(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a YYYY-MM-DD calendar date")
        }
        self = date
    }

    /// Encodes the date as a `YYYY-MM-DD` string.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// The `YYYY-MM-DD` layout.
private enum WireFormat {
    static let length = 10
    static let firstSeparator = 4
    static let secondSeparator = 7
    static let separator = UInt8(ascii: "-")
    static let yearDigits = 0..<4
    static let monthDigits = 5..<7
    static let dayDigits = 8..<10
    static let yearWidth = 4
    static let fieldWidth = 2
    private static let zero = UInt8(ascii: "0")
    private static let nine = UInt8(ascii: "9")
    private static let radix = 10

    /// The number written by `digits`, or `nil` when one of them is not an ASCII digit. A sign,
    /// a space or a non-ASCII digit is refused, which `Int(_:)` would not all do.
    static func number(_ digits: ArraySlice<UInt8>) -> Int? {
        var value = 0
        for digit in digits {
            guard (zero...nine).contains(digit) else {
                return nil
            }
            value = value * radix + Int(digit - zero)
        }
        return value
    }

    static func padded(_ value: Int, to width: Int) -> String {
        let digits = String(value)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}

/// Day counting on the proleptic Gregorian calendar.
///
/// The conversion works in 400-year eras of a fixed number of days, with the year taken to start
/// on 1 March so the leap day is the last day of its year. Every representable year is positive,
/// which is what lets plain integer division stand for the floor the method needs.
private enum Gregorian {
    static let firstYear = 1
    static let lastYear = 9999
    static let monthsPerYear = 12
    static let daysInDecember = 31
    static let daysPerWeek = 7
    static let secondsPerDay = 86_400
    /// 1970-01-01 was a Thursday, three days after a Monday.
    static let epochDaysSinceMonday = 3

    private static let february = 2
    private static let daysInFebruary = 28
    private static let daysInLeapFebruary = 29
    private static let shortMonths: Set<Int> = [4, 6, 9, 11]
    private static let daysInShortMonth = 30
    private static let daysInLongMonth = 31

    private static let yearsPerEra = 400
    private static let daysPerEra = 146_097
    private static let daysPerYear = 365
    private static let yearsPerLeapCycle = 4
    private static let yearsPerCentury = 100
    private static let daysPerLeapCycle = 1_460
    private static let daysPerCentury = 36_524
    /// Days from 0000-03-01 to 1970-01-01.
    private static let epochOffset = 719_468
    /// The months from March to July and from August to December repeat a 153-day pattern.
    private static let daysPerFiveMonths = 153
    private static let monthsPerPattern = 5
    private static let patternRounding = 2
    private static let march = 3
    private static let monthsBeforeMarch = 9
    private static let firstMonthOfNextYear = 10

    static func isLeap(_ year: Int) -> Bool {
        year.isMultiple(of: yearsPerLeapCycle)
            && (!year.isMultiple(of: yearsPerCentury) || year.isMultiple(of: yearsPerEra))
    }

    static func daysIn(month: Int, year: Int) -> Int {
        if month == february {
            return isLeap(year) ? daysInLeapFebruary : daysInFebruary
        }
        return shortMonths.contains(month) ? daysInShortMonth : daysInLongMonth
    }

    /// Days from 1970-01-01 to the given day.
    static func dayNumber(year: Int, month: Int, day: Int) -> Int {
        let marchYear = month <= february ? year - 1 : year
        let era = marchYear / yearsPerEra
        let yearOfEra = marchYear - era * yearsPerEra
        let marchMonth = month > february ? month - march : month + monthsBeforeMarch
        let dayOfYear = (daysPerFiveMonths * marchMonth + patternRounding) / monthsPerPattern + day - 1
        let dayOfEra =
            yearOfEra * daysPerYear + yearOfEra / yearsPerLeapCycle - yearOfEra / yearsPerCentury + dayOfYear
        return era * daysPerEra + dayOfEra - epochOffset
    }

    /// The day `dayNumber` days after 1970-01-01. `dayNumber` must name a day from year 1 on.
    static func civil(dayNumber: Int) -> YearMonthDay {
        let shifted = dayNumber + epochOffset
        let era = shifted / daysPerEra
        let dayOfEra = shifted - era * daysPerEra
        let yearOfEra =
            (dayOfEra - dayOfEra / daysPerLeapCycle + dayOfEra / daysPerCentury - dayOfEra / (daysPerEra - 1))
            / daysPerYear
        let dayOfYear =
            dayOfEra - (daysPerYear * yearOfEra + yearOfEra / yearsPerLeapCycle - yearOfEra / yearsPerCentury)
        let marchMonth = (monthsPerPattern * dayOfYear + patternRounding) / daysPerFiveMonths
        let day = dayOfYear - (daysPerFiveMonths * marchMonth + patternRounding) / monthsPerPattern + 1
        let month = marchMonth < firstMonthOfNextYear ? marchMonth + march : marchMonth - monthsBeforeMarch
        let year = yearOfEra + era * yearsPerEra
        return YearMonthDay(year: month <= february ? year + 1 : year, month: month, day: day)
    }
}

/// A day as its three calendar numbers, before they are checked.
private struct YearMonthDay {
    let year: Int
    let month: Int
    let day: Int
}
