// ABOUTME: What the server knows of the account beyond the session's user: the onboarding answers and steps.
// ABOUTME: Mirrors `OnboardingStatusResponse` in dravr-platform `crates/pierre-server/src/routes/onboarding.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The answer of `GET /api/me/onboarding-status`.
///
/// It carries the account facts the session's `UserInfo` does not: whether the person said they
/// coach others, whether they train, whether they own their plan, and whether they still have no
/// real data source.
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
    /// Whether the person trains: `false` for a coach who does not, `nil` while the server holds
    /// no answer. The server decides it from the steps; nothing here derives it from ``steps``.
    /// Read it through ``servesTraining``, which says what an unknown answer means.
    public internal(set) var trains: Bool?
    /// Whether the person owns their plan: `false` while they share with a group's coach who is
    /// someone else, `nil` when the server could not tell. It says nothing of whether they train.
    /// Read it through ``ownsPlan``, which says what an unknown answer means.
    public let selfCoached: Bool?

    /// Whether to show the person's own training: their plan, their day and the check-in. Only a
    /// stated « I do not train » takes it away, never a missing answer.
    public var servesTraining: Bool {
        trains != false
    }

    /// Whether the person's plan is theirs to write. A missing answer reads as coached, so the
    /// screens that write a plan never open on a guess.
    public var ownsPlan: Bool {
        selfCoached == true
    }

    /// Whether the health check is still to answer: the person said they train and the server holds no
    /// completed one, as the web asks for it before a first plan. An answer the server does not hold
    /// asks nothing: answering the check would overwrite the step it reads « I do not train » from.
    public var owesHealthCheck: Bool {
        trains == true && !steps.contains { $0.stepID == HealthCheckEndpoints.stepID && $0.status == .complete }
    }

    enum CodingKeys: String, CodingKey {
        case needsProviderConnection = "needs_provider_connection"
        case pillarsCovered = "pillars_covered"
        case pillarsTotal = "pillars_total"
        case onboardingComplete = "onboarding_complete"
        case steps
        case chosenChannel = "chosen_channel"
        case coachesOthers = "coaches_others"
        case settledByInvite = "settled_by_invite"
        case trains
        case selfCoached = "self_coached"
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
