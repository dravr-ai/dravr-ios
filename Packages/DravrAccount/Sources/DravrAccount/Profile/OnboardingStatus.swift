// ABOUTME: What the server knows of the account beyond the session's user: the onboarding answers and steps.
// ABOUTME: Mirrors `OnboardingStatusResponse` in dravr-platform `crates/pierre-server/src/routes/onboarding.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The answer of `GET /api/me/onboarding-status`.
///
/// It carries the two account facts the session's `UserInfo` does not: whether the person said
/// they coach others, and whether they still have no real data source.
public struct OnboardingStatus: Decodable, Equatable, Sendable {
    /// Whether the account has no real provider connection. A started or finished import counts
    /// as one; a demo connection does not.
    public let needsProviderConnection: Bool
    /// How many onboarding topics the person has covered.
    public let pillarsCovered: Int
    /// How many onboarding topics there are.
    public let pillarsTotal: Int
    /// Whether every topic is covered.
    public let onboardingComplete: Bool
    /// The steps the person reached. A step that is absent is still pending.
    public let steps: [OnboardingStep]
    /// The messaging channel chosen during onboarding, when one was.
    public let chosenChannel: String?
    /// Whether the person answered "I coach others". A role they stated; it grants nothing.
    public let coachesOthers: Bool
    /// Whether a coach-seat invitation settled the role and the seat before onboarding began.
    public let settledByInvite: Bool

    enum CodingKeys: String, CodingKey {
        case needsProviderConnection = "needs_provider_connection"
        case pillarsCovered = "pillars_covered"
        case pillarsTotal = "pillars_total"
        case onboardingComplete = "onboarding_complete"
        case steps
        case chosenChannel = "chosen_channel"
        case coachesOthers = "coaches_others"
        case settledByInvite = "settled_by_invite"
    }
}

/// One onboarding step the person reached.
public struct OnboardingStep: Decodable, Equatable, Sendable {
    /// The step's id, for example `connect_provider` or `check_in`.
    public let stepID: String
    /// Where the step stands.
    public let status: OnboardingStepStatus

    enum CodingKeys: String, CodingKey {
        case stepID = "step_id"
        case status
    }
}

/// Where a reached onboarding step stands. Open-ended so a status this build does not know
/// still decodes.
public struct OnboardingStepStatus: RawRepresentable, Hashable, Codable, Sendable {
    /// The status as the server spells it.
    public let rawValue: String

    /// Creates a status from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Done.
    public static let complete = Self(rawValue: "complete")
    /// Passed over by the person.
    public static let skipped = Self(rawValue: "skipped")
    /// Not part of this person's journey.
    public static let notApplicable = Self(rawValue: "not_applicable")
}

/// A colour scheme pinned across the person's devices.
public struct ThemePin: RawRepresentable, Hashable, Codable, Sendable {
    /// The pin as the server spells it.
    public let rawValue: String

    /// Creates a pin from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Always light.
    public static let light = Self(rawValue: "light")
    /// Always dark.
    public static let dark = Self(rawValue: "dark")
}
