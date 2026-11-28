// ABOUTME: The closed vocabularies of the plan card, each kept open-ended on the client.
// ABOUTME: A word this build does not know still decodes, so a server that adds one never breaks a plan read.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The kind of a season phase (dravr-cageux `PhaseKind`).
public struct PlanPhaseKind: RawRepresentable, Hashable, Codable, Sendable {
    /// The kind as the server spells it.
    public let rawValue: String

    /// Creates a kind from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// General preparation before the base.
    public static let prep = Self(rawValue: "prep")
    /// Aerobic base.
    public static let base = Self(rawValue: "base")
    /// Build.
    public static let build = Self(rawValue: "build")
    /// Event-specific work.
    public static let specialty = Self(rawValue: "specialty")
    /// Peak.
    public static let peak = Self(rawValue: "peak")
    /// Taper before the race.
    public static let taper = Self(rawValue: "taper")
    /// Race week.
    public static let race = Self(rawValue: "race")
    /// Transition between seasons.
    public static let transition = Self(rawValue: "transition")
    /// Recovery.
    public static let recovery = Self(rawValue: "recovery")
}

/// A race's priority in the athlete's calendar (`RacePriority`).
public struct RacePriority: RawRepresentable, Hashable, Codable, Sendable {
    /// The priority as the server spells it.
    public let rawValue: String

    /// Creates a priority from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The goal race the plan builds toward.
    public static let goal = Self(rawValue: "A")
    /// A secondary race worth a short taper.
    public static let secondary = Self(rawValue: "B")
    /// A training race ridden through.
    public static let training = Self(rawValue: "C")
}

/// Who chose the plan's flavour (`SelectedBy`).
public struct FlavourSelection: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The selection rule's proposal, taken as proposed.
    public static let rule = Self(rawValue: "rule")
    /// A human coach chose or overrode.
    public static let coach = Self(rawValue: "coach")
    /// The athlete chose or overrode.
    public static let athlete = Self(rawValue: "athlete")
}

/// Which authorship tier a day's template came from (`TemplateSource`).
public struct TemplateSource: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The agent package's own template.
    public static let package = Self(rawValue: "package")
    /// The Dravr catalogue.
    public static let catalogue = Self(rawValue: "catalogue")
    /// The athlete's own saved session.
    public static let athlete = Self(rawValue: "athlete")
}

/// A day's sport as a family preset reads it (dravr-cageux `SportFamily`).
public struct PresetSport: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Cycling, on any bike.
    public static let ride = Self(rawValue: "ride")
    /// Running, on any surface.
    public static let run = Self(rawValue: "run")
    /// Swimming.
    public static let swim = Self(rawValue: "swim")
}

/// What a session is for (dravr-cageux `WorkoutPurpose`), such as `threshold` or `endurance_long`.
///
/// No value is named here: the vocabulary is the training science's and grows with it, and a
/// client only ever words a purpose by its key (`companion.plan.purpose.<purpose>`).
public struct WorkoutPurpose: RawRepresentable, Hashable, Codable, Sendable {
    /// The purpose as the server spells it.
    public let rawValue: String

    /// Creates a purpose from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// The one chip a day's evidence earns (`EvidenceChipKind`), worded as `companion.plan.evidence.<kind>`.
public struct EvidenceKind: RawRepresentable, Hashable, Codable, Sendable {
    /// The kind as the server spells it.
    public let rawValue: String

    /// Creates a kind from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A coaching convention no trial stands behind.
    public static let convention = Self(rawValue: "convention")
    /// A trial run in another sport.
    public static let transposed = Self(rawValue: "transposed")
    /// Acute responses only.
    public static let acuteOnly = Self(rawValue: "acute_only")
    /// Uncontrolled studies only.
    public static let uncontrolledOnly = Self(rawValue: "uncontrolled_only")
    /// Acute responses in uncontrolled studies.
    public static let acuteUncontrolled = Self(rawValue: "acute_uncontrolled")
}

/// Why an evidence chip cites no study (`EvidenceNoteKind`), worded as `companion.plan.evidence.<kind>`.
public struct EvidenceNoteKind: RawRepresentable, Hashable, Codable, Sendable {
    /// The kind as the server spells it.
    public let rawValue: String

    /// Creates a kind from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A convention has no study to cite.
    public static let noBasisConvention = Self(rawValue: "no_basis_convention")
    /// The trial behind it was run in another sport.
    public static let noBasisTransposed = Self(rawValue: "no_basis_transposed")
}

/// Why a day's fuelling amounts were withheld (`WithheldReason`).
public struct WithheldReason: RawRepresentable, Hashable, Codable, Sendable {
    /// The reason as the server spells it.
    public let rawValue: String

    /// Creates a reason from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A medical or PAR-Q flag is on the athlete's file.
    public static let medicalFlag = Self(rawValue: "medical_flag")
    /// Served outside Dravr's own apps, where amounts are withheld for everyone.
    public static let externalTransport = Self(rawValue: "external_transport")
}

/// Who sets the amounts the platform withheld (`FigureAuthority`).
public struct FigureAuthority: RawRepresentable, Hashable, Codable, Sendable {
    /// The authority as the server spells it.
    public let rawValue: String

    /// Creates an authority from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The athlete's clinician.
    public static let clinician = Self(rawValue: "clinician")
    /// Not stated.
    public static let notStated = Self(rawValue: "not_stated")
}

/// How much of a figure summed over several workouts is Garmin-sourced (`GarminContribution`).
///
/// Garmin's brand guidelines owe such a figure a line naming Garmin as its source or as one of
/// them. A view that sums the calendar's workouts shows that line; a view that lists them does
/// not need it, because each row carries its own ``HomeActivity/attribution``.
public struct GarminContribution: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Every workout behind the figure carries Garmin-sourced data.
    public static let sole = Self(rawValue: "sole")
    /// Some workouts behind the figure do, others do not.
    public static let part = Self(rawValue: "part")
}
