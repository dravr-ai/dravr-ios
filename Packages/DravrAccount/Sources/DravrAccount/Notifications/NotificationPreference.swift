// ABOUTME: The per-category notification preference: on or off, quiet hours, a daily cap.
// ABOUTME: Mirrors dravr-commere's `NotificationPreferenceItem`; a write restates the whole row because the server upserts it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// A notification category. Open-ended so a category this build does not know still decodes.
public struct NotificationCategory: RawRepresentable, Hashable, Codable, Sendable {
    /// The category as the server spells it.
    public let rawValue: String

    /// Creates a category from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Synced activities and load alerts.
    public static let training = Self(rawValue: "training")
    /// Recovery scores and overtraining alerts.
    public static let recovery = Self(rawValue: "recovery")
    /// The agent's messages and plan updates. Its quiet hours also hold a check-in back.
    public static let coach = Self(rawValue: "coach")
    /// Personal records and milestones.
    public static let achievement = Self(rawValue: "achievement")
    /// Connection and sync problems.
    public static let system = Self(rawValue: "system")

    /// The categories the server accepts, in the order a settings screen lists them.
    public static let all: [Self] = [.training, .recovery, .coach, .achievement, .system]
}

/// One category's preference.
///
/// Quiet hours are `HH:MM` strings in ``timezone``. The server does not check their format on
/// a write, and a value it cannot read later reads back as no quiet hours.
public struct NotificationPreference: Codable, Equatable, Sendable {
    /// The category.
    public var category: NotificationCategory
    /// Whether the category notifies at all.
    public var enabled: Bool
    /// Per-type toggles. Stored and returned by the server, which reads none of them; kept so a
    /// write does not erase what another client stored.
    public var subPreferences: JSONValue?
    /// When quiet hours start, as `HH:MM`.
    public var quietHoursStart: String?
    /// When quiet hours end, as `HH:MM`.
    public var quietHoursEnd: String?
    /// The IANA time zone the quiet hours are read in.
    public var timezone: String?
    /// The most notifications a day, 0 to 1000; `nil` for the server's default.
    public var maxPerDay: Int?

    /// Creates a preference. With only a category it is the default the server applies to a
    /// category nobody changed: on, no quiet hours, no cap of its own.
    public init(
        category: NotificationCategory,
        enabled: Bool = true,
        subPreferences: JSONValue? = nil,
        quietHoursStart: String? = nil,
        quietHoursEnd: String? = nil,
        timezone: String? = nil,
        maxPerDay: Int? = nil
    ) {
        self.category = category
        self.enabled = enabled
        self.subPreferences = subPreferences
        self.quietHoursStart = quietHoursStart
        self.quietHoursEnd = quietHoursEnd
        self.timezone = timezone
        self.maxPerDay = maxPerDay
    }

    enum CodingKeys: String, CodingKey {
        case category
        case enabled
        case subPreferences = "sub_preferences"
        case quietHoursStart = "quiet_hours_start"
        case quietHoursEnd = "quiet_hours_end"
        case timezone
        case maxPerDay = "max_per_day"
    }
}

/// The account's notification preferences (`GET /api/notifications/preferences`).
///
/// The server returns only the categories the person changed. ``preference(for:)`` answers for
/// any category, with the default for one that was never changed.
public struct NotificationPreferences: Decodable, Equatable, Sendable {
    /// The categories the person changed.
    public private(set) var overrides: [NotificationPreference]

    enum CodingKeys: String, CodingKey {
        case overrides = "preferences"
    }

    /// The preference in force for `category`.
    public func preference(for category: NotificationCategory) -> NotificationPreference {
        overrides.first { $0.category == category } ?? NotificationPreference(category: category)
    }

    /// Records the row the server stored.
    mutating func store(_ preference: NotificationPreference) {
        overrides.removeAll { $0.category == preference.category }
        overrides.append(preference)
    }
}
