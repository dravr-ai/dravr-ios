// ABOUTME: One entry of a date on the plan: a session or the rest entry, with its steps, fuelling and evidence.
// ABOUTME: Mirrors `DayCard` in dravr-platform `crates/pierre-services/src/plan_card/day.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Where a session sits in the plan: its date and its place among that date's entries.
///
/// A session has no id on the server. A date holds up to five entries, and every route that
/// reads or changes one names it by this pair.
public struct SessionAddress: Hashable, Sendable {
    /// The date, as the plan stores it.
    public let date: PlanDate
    /// The entry's position on its date, from 0, the rest entry included.
    public let position: Int

    /// Creates an address.
    public init(date: PlanDate, position: Int) {
        self.date = date
        self.position = position
    }
}

/// One entry of a date: a session, or the entry that keeps the day free.
public struct PlanDay: Equatable, Sendable, Identifiable {
    /// The date.
    public let date: PlanDate
    /// The sport, as a free plan word ("run", "gravel", "rest").
    public let sport: String
    /// The session in the words of whoever wrote it. This is its title.
    public let workout: String
    /// The planned duration in minutes, as stored. Omitted when the day states none (a rest day).
    public let durationMinutes: Int?
    /// The intensity as written ("Z2", "3x8min @ 88-93% FTP"); empty on a rest day.
    public let intensity: String
    /// Whether the entry is a rest day.
    public let isRest: Bool
    /// The session's structure. Omitted on the wire when the day carries none.
    public let steps: [PlanStep]
    /// What to take in, when prescribed and this athlete may see the rates.
    public let fueling: PlanFueling?
    /// In place of ``fueling``: why the rates are absent and who sets them.
    public let fuelingWithheld: FuelingWithheld?
    /// The template the day instantiates, when it does.
    public let templateSlug: String?
    /// Which tier that template came from.
    public let templateSource: TemplateSource?
    /// The outside-the-evidence warning in the language of the turn that saved the day: what a
    /// client prints only when it holds no words for ``isOutsideEvidence``.
    public let outsideEvidence: String?
    /// Whether the session sits outside its family's evidence. Omitted on the wire when false.
    public let isOutsideEvidence: Bool
    /// Where the day's evidence sits when it is weaker than a trial in this sport.
    public let evidence: DayEvidence?
    /// "Counts as <purpose>" in the saving turn's language, when an edit relabelled the session.
    public let countsAs: String?
    /// The purpose that edit relabelled the session to.
    public let countsAsPurpose: WorkoutPurpose?
    /// The family preset the day instantiates, when it names one.
    public let templatePreset: String?
    /// The values the day fills its preset with, when it states any.
    public let templateParameters: TemplateValues?
    /// The day's sport as a family preset reads it, when it is one of the three a preset is for.
    public let presetSport: PresetSport?
    /// The session a coach's edit replaced. Only a day of a coach's draft carries one.
    public let edited: DayEdit?
    /// The entry's position among its date's entries, from 0, the rest entry included. A card saved
    /// before the key travelled has none, which reads as 0: its dates held one entry each.
    public let position: Int
    /// Whether a coach added this session in their draft. Omitted on the wire when false.
    public let isAdded: Bool
    /// Whether the coach marked this session as their own call. Omitted on the wire when false.
    public let isCoachCall: Bool

    /// How the plan routes address this entry.
    public var address: SessionAddress {
        SessionAddress(date: date, position: position)
    }

    /// The entry's identity in a list. A session has no id of its own.
    public var id: SessionAddress {
        address
    }

    enum CodingKeys: String, CodingKey {
        case date
        case sport
        case workout
        case durationMinutes = "duration_min"
        case intensity
        case isRest = "rest"
        case steps
        case fueling
        case fuelingWithheld = "fueling_withheld"
        case templateSlug = "template_slug"
        case templateSource = "template_source"
        case outsideEvidence = "outside_evidence"
        case isOutsideEvidence = "outside"
        case evidence
        case countsAs = "counts_as"
        case countsAsPurpose = "counts_as_purpose"
        case templatePreset = "template_preset"
        case templateParameters = "template_params"
        case presetSport = "family_sport"
        case edited
        case position
        case isAdded = "added"
        case isCoachCall = "coach_call"
    }
}

extension PlanDay: Decodable {
    /// Decodes the entry, reading the keys the server leaves out as empty or false.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(PlanDate.self, forKey: .date)
        sport = try container.decode(String.self, forKey: .sport)
        workout = try container.decode(String.self, forKey: .workout)
        durationMinutes = try container.decodeIfPresent(Int.self, forKey: .durationMinutes)
        intensity = try container.decode(String.self, forKey: .intensity)
        isRest = try container.decode(Bool.self, forKey: .isRest)
        steps = try container.omittedWhenEmpty([PlanStep].self, forKey: .steps)
        fueling = try container.decodeIfPresent(PlanFueling.self, forKey: .fueling)
        fuelingWithheld = try container.decodeIfPresent(FuelingWithheld.self, forKey: .fuelingWithheld)
        templateSlug = try container.decodeIfPresent(String.self, forKey: .templateSlug)
        templateSource = try container.decodeIfPresent(TemplateSource.self, forKey: .templateSource)
        outsideEvidence = try container.decodeIfPresent(String.self, forKey: .outsideEvidence)
        isOutsideEvidence = try container.omittedWhenFalse(forKey: .isOutsideEvidence)
        evidence = try container.decodeIfPresent(DayEvidence.self, forKey: .evidence)
        countsAs = try container.decodeIfPresent(String.self, forKey: .countsAs)
        countsAsPurpose = try container.decodeIfPresent(WorkoutPurpose.self, forKey: .countsAsPurpose)
        templatePreset = try container.decodeIfPresent(String.self, forKey: .templatePreset)
        templateParameters = try container.decodeIfPresent(TemplateValues.self, forKey: .templateParameters)
        presetSport = try container.decodeIfPresent(PresetSport.self, forKey: .presetSport)
        edited = try container.decodeIfPresent(DayEdit.self, forKey: .edited)
        position = try container.decodeIfPresent(Int.self, forKey: .position) ?? 0
        isAdded = try container.omittedWhenFalse(forKey: .isAdded)
        isCoachCall = try container.omittedWhenFalse(forKey: .isCoachCall)
    }
}

/// One step of a session's structure (dravr-cageux `WorkoutStep`).
///
/// Consecutive steps with the same ``repeatCount`` above 1 and the same ``repeatGroup`` are one
/// set, done in order that many times: 4 x (8 min on, 4 min off) is two steps each repeating 4.
public struct PlanStep: Decodable, Equatable, Sendable {
    /// The step's label ("Warm-up", "Interval", "Recovery", "Cool-down").
    public let label: String
    /// The duration in seconds; 0 for a step set by distance alone.
    public let durationSeconds: Int
    /// The distance in metres, for a distance-based step.
    public let distanceMeters: Double?
    /// The target as a zone label ("Z2", "Threshold"). The step carries no numeric target.
    public let targetZone: String
    /// How many times the step is done; 1 outside a set.
    public let repeatCount: Int
    /// Which set the step belongs to, when the producer numbers its sets.
    public let repeatGroup: Int?
    /// A free-form note on the step.
    public let note: String?

    enum CodingKeys: String, CodingKey {
        case label
        case durationSeconds = "duration_seconds"
        case distanceMeters = "distance_meters"
        case targetZone = "target_zone"
        case repeatCount = "repeat"
        case repeatGroup = "repeat_group"
        case note
    }
}

/// A session's fuelling target (dravr-cageux `FuelingProtocol`).
public struct PlanFueling: Decodable, Equatable, Sendable {
    /// Carbohydrate, in grams per hour.
    public let carbsGramsPerHour: Double
    /// Fluid, in millilitres per hour.
    public let fluidMillilitresPerHour: Double
    /// The estimated sodium lost, in milligrams per hour. A loss, never an intake target, and
    /// absent means unknown.
    public let sodiumMilligramsPerHour: Double?
    /// The carbohydrate source when the rate depends on it ("glucose:fructose 1:0.8").
    public let carbSource: String?

    enum CodingKeys: String, CodingKey {
        case carbsGramsPerHour = "carbs_g_per_h"
        case fluidMillilitresPerHour = "fluid_ml_per_h"
        case sodiumMilligramsPerHour = "sodium_mg_per_h"
        case carbSource = "carb_source"
    }
}

/// The statement that a day's fuelling amounts were withheld, and why.
public struct FuelingWithheld: Decodable, Equatable, Sendable {
    /// Why the amounts are absent.
    public let reason: WithheldReason
    /// Who sets them instead.
    public let setBy: FigureAuthority
    /// The server's statement in plain English. A client shows its own localized line.
    public let note: String

    enum CodingKeys: String, CodingKey {
        case reason
        case setBy = "set_by"
        case note
    }
}

/// The evidence chip of a day.
public struct DayEvidence: Decodable, Equatable, Sendable {
    /// The chip by name, which a client words in its reader's language.
    public let kind: EvidenceKind
    /// The chip in the language of the turn that saved the day.
    public let label: String
    /// The studies the chip rests on, as cited. Omitted when it cites none.
    public let basis: String?
    /// What the chip opens on in place of ``basis``, in the saving turn's language.
    public let note: String?
    /// ``note`` by name. Omitted when ``note`` is.
    public let noteKind: EvidenceNoteKind?

    enum CodingKeys: String, CodingKey {
        case kind
        case label
        case basis
        case note
        case noteKind = "note_kind"
    }
}

/// The values a day states on its family preset. Each is omitted when the day does not state it.
public struct TemplateValues: Decodable, Equatable, Sendable {
    /// Sets.
    public let sets: Int?
    /// Reps per set.
    public let reps: Int?
    /// The work bout, in seconds.
    public let workSeconds: Int?
    /// The rest between reps, in seconds.
    public let restSeconds: Int?
    /// The rest between sets, in seconds.
    public let setRestSeconds: Int?
    /// The whole session, in minutes.
    public let durationMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case sets
        case reps
        case workSeconds = "work_seconds"
        case restSeconds = "rest_seconds"
        case setRestSeconds = "set_rest_seconds"
        case durationMinutes = "duration_minutes"
    }
}

/// The session a coach's edit replaced on a day of their draft.
public struct DayEdit: Decodable, Equatable, Sendable {
    /// The replaced session's workout, as the day wrote it.
    public let workout: String
    /// Whether the replaced day was a rest day.
    public let rest: Bool
}
