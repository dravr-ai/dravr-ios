// ABOUTME: The state of « Je précise… »: legs, energy and pain, a note and a pause, and the answer they make.
// ABOUTME: Legs and energy start on normal; pain starts on nothing, so the answer is always the athlete's own pick.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Observation

/// The detailed form being filled in.
@MainActor
@Observable
public final class CheckInForm {
    /// How the legs feel.
    public var legs = CheckInLegs.normal
    /// How much energy there is.
    public var energy = CheckInEnergy.normal
    /// The pain; `nil` until the athlete picks one.
    public var pain: CheckInPainLevel?
    /// The note for the coach, held to the length the server takes.
    public var note = "" {
        didSet {
            if note.unicodeScalars.count > CheckInDetail.noteLimit {
                note = String(String.UnicodeScalarView(note.unicodeScalars.prefix(CheckInDetail.noteLimit)))
            }
        }
    }
    /// The pause the athlete starts; `nil` for none.
    public var pause: CheckInPause?

    /// Creates the form, filled from `answer` when it is the detailed one being changed.
    public init(editing answer: CheckInAnswer? = nil) {
        guard let detail = answer?.detail else {
            return
        }
        legs = detail.legs
        energy = detail.energy
        pain = detail.pain
        note = detail.note ?? ""
        pause = detail.pause
    }

    /// Whether the form can be sent: the pain is picked.
    public var canSend: Bool {
        pain != nil
    }

    /// Starts `pause`, or stops it when it is the one already chosen.
    public func togglePause(_ choice: CheckInPause) {
        pause = pause == choice ? nil : choice
    }

    /// The answer the form makes, `nil` until the pain is picked.
    public var answer: CheckInAnswer? {
        guard let pain,
            let detail = try? CheckInDetail(legs: legs, energy: energy, pain: pain, note: note, pause: pause)
        else {
            return nil
        }
        return CheckInAnswer(detail: detail)
    }
}
