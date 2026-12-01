// ABOUTME: The check-in routine as the athlete sets it: a cadence, at an hour the server owns.
// ABOUTME: Mirrors `CheckInBody` in dravr-platform `crates/pierre-server/src/routes/check_in.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// How often Dravr checks in. Open-ended so a cadence this build does not know still decodes.
public struct CheckInCadence: RawRepresentable, Hashable, Codable, Sendable {
    /// The cadence as the server spells it.
    public let rawValue: String

    /// Creates a cadence from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Every day.
    public static let daily = Self(rawValue: "daily")
    /// Monday, Wednesday and Friday.
    public static let threePerWeek = Self(rawValue: "three_per_week")
    /// Monday.
    public static let weekly = Self(rawValue: "weekly")
    /// Never.
    public static let off = Self(rawValue: "off")
}

/// The check-in routine (`GET` and `PUT /api/me/check-in`).
public struct CheckInPreference: Decodable, Equatable, Sendable {
    /// The cadence the person chose; `nil` when they never chose one, and are then never
    /// checked in on.
    public let cadence: CheckInCadence?
    /// The local hour a due check-in goes out from: the one the person chose, else the server's
    /// default. Routines fire on whole hours, from ``hours``.
    public let localHour: Int

    /// The hours a check-in can go out from: nothing wakes the person before 5.
    public static let hours = 5...23

    enum CodingKeys: String, CodingKey {
        case cadence
        case localHour = "local_hour"
    }
}
