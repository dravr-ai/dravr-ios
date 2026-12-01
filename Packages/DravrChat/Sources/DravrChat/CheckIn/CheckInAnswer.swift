// ABOUTME: The check-in's answer: the three one-tap answers, and « Je précise… » with the form behind it.
// ABOUTME: Mirrors `CheckInAnswer` of dravr-platform `crates/pierre-core/src/models/check_in_answer.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The canonical answers, in the order every surface shows them.
public enum CheckInAnswerKind: String, Codable, CaseIterable, Sendable {
    /// « Le plan me va ».
    case planOk = "plan_ok"
    /// « Fatigue : allège un peu ».
    case fatigue
    /// « Douleur ou malade »: tells the human coach at once.
    case painOrIll = "pain_or_ill"
    /// « Je précise… »: the form, which comes with its detail.
    case detailed
}

/// How the legs feel.
public enum CheckInLegs: String, Codable, CaseIterable, Sendable {
    case fresh
    case normal
    case heavy
}

/// How much energy the athlete has.
public enum CheckInEnergy: String, Codable, CaseIterable, Sendable {
    case high
    case normal
    case low
}

/// The pain the athlete reports.
public enum CheckInPainLevel: String, Codable, CaseIterable, Sendable {
    case none
    case light
    /// A strong pain tells the human coach at once.
    case strong
}

/// Why the athlete pauses training; each tells the human coach at once.
public enum CheckInPause: String, Codable, CaseIterable, Sendable {
    case illness
    case injury
    case travel
}

/// Why an answer is not one the server takes.
public enum CheckInAnswerError: Error, Equatable, Sendable {
    /// « Je précise… » without its form.
    case detailMissing
    /// A one-tap answer with a form.
    case detailUnexpected
    /// A note longer than ``CheckInDetail/noteLimit`` Unicode scalars.
    case noteTooLong
}

/// The form behind « Je précise… ». It never asks what a source already measured: sleep is shown
/// beside it as a fact, so it has no field here.
public struct CheckInDetail: Codable, Equatable, Sendable {
    /// The longest note the server takes, in Unicode scalars: the server counts `chars()`, not
    /// the grapheme clusters `String.count` does.
    public static let noteLimit = 500

    /// How the legs feel.
    public let legs: CheckInLegs
    /// How much energy there is.
    public let energy: CheckInEnergy
    /// The pain, always the athlete's own pick: the form preselects nothing.
    public let pain: CheckInPainLevel
    /// The note for the coach, trimmed, never empty.
    public let note: String?
    /// The pause they start, if any.
    public let pause: CheckInPause?

    /// Creates the form's answer. A blank note is no note.
    ///
    /// - Throws: ``CheckInAnswerError/noteTooLong``.
    public init(
        legs: CheckInLegs, energy: CheckInEnergy, pain: CheckInPainLevel, note: String? = nil,
        pause: CheckInPause? = nil
    ) throws(CheckInAnswerError) {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmed, trimmed.unicodeScalars.count > Self.noteLimit {
            throw .noteTooLong
        }
        self.legs = legs
        self.energy = energy
        self.pain = pain
        self.note = trimmed?.isEmpty == false ? trimmed : nil
        self.pause = pause
    }

    /// Whether this form tells the human coach at once: a strong pain or any pause.
    public var alertsCoach: Bool {
        pain == .strong || pause != nil
    }
}

/// One check-in answer: a canonical one, or the form.
public struct CheckInAnswer: Codable, Equatable, Sendable {
    /// Which answer it is.
    public let kind: CheckInAnswerKind
    /// The form, only on ``CheckInAnswerKind/detailed``.
    public let detail: CheckInDetail?

    private enum CodingKeys: String, CodingKey {
        case kind = "answer"
        case detail
    }

    /// Creates an answer.
    ///
    /// - Throws: ``CheckInAnswerError`` when `detail` is missing on the form or present on a tap.
    public init(kind: CheckInAnswerKind, detail: CheckInDetail? = nil) throws(CheckInAnswerError) {
        switch (kind, detail) {
        case (.detailed, nil): throw .detailMissing
        case (.planOk, .some), (.fatigue, .some), (.painOrIll, .some): throw .detailUnexpected
        default: break
        }
        self.kind = kind
        self.detail = detail
    }

    /// The form's answer.
    public init(detail: CheckInDetail) {
        kind = .detailed
        self.detail = detail
    }

    /// A one-tap answer; the form's has its own initializer.
    public static func tap(_ kind: CheckInAnswerKind) throws(CheckInAnswerError) -> Self {
        try Self(kind: kind)
    }

    /// Reads an answer as the server writes it, refusing one that breaks the pairing.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                kind: container.decode(CheckInAnswerKind.self, forKey: .kind),
                detail: container.decodeIfPresent(CheckInDetail.self, forKey: .detail))
        } catch let error as CheckInAnswerError {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "check-in answer: \(error)"))
        }
    }

    /// Whether this answer tells the human coach at once.
    public var alertsCoach: Bool {
        kind == .painOrIll || detail?.alertsCoach == true
    }
}
