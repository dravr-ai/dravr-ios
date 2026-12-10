// ABOUTME: The observable state of the coach's Aujourd'hui: the morning digest, and each Valider / Garder sent from it.
// ABOUTME: A decision publishes the digest the server answers with; a refusal leaves a note under the athlete's name.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What became of the last call the coach made on one athlete's proposal.
public enum DecisionNote: Equatable, Sendable {
    /// The server applied the call; the proposal left the digest.
    case decided(DigestCall, name: String)
    /// The athlete's plan moved under the draft, so nothing was published; the coach decides it
    /// in the athlete's workspace.
    case conflict(name: String)
    /// The coach may no longer act for the athlete: they stopped sharing, or left the group.
    case notCoached(name: String)
    /// The call did not reach the server, or the server failed it; the coach may send it again.
    case failed(name: String)
}

/// The outcome of the last call on one athlete.
public struct DecisionRecord: Equatable, Sendable {
    /// The athlete the call was on.
    public let athleteUserID: String
    /// What became of it.
    public let note: DecisionNote
    /// The model's call count when it was made, which tells a note made since a read began from
    /// one an older read already covered.
    let serial: Int
}

/// What the coach's Aujourd'hui renders from and decides through.
///
/// ```swift
/// @State private var today = app.makeCoachTodayModel()
/// .task { await today.load() }
/// Button(decision.validateLabel) { Task { await today.decide(.validate, on: decision) } }
/// ```
@MainActor
@Observable
public final class CoachTodayModel {
    /// The digest.
    public private(set) var digest = Loadable<CoachDigest>()
    /// The athletes whose call is in flight, so their two buttons wait for the answer.
    public private(set) var deciding: Set<String> = []
    /// The last call's outcome per athlete, by athlete id, in the order the calls were made.
    public private(set) var notes: [DecisionRecord] = []

    private let endpoints: CoachDeskEndpoints
    /// The serial the next recorded call takes.
    private var nextSerial = 0

    /// `details.reason` of a decision on a proposal that no longer waits on the coach.
    nonisolated static let nothingPendingReason = "nothing_pending"
    /// `details.reason` of a decision the coaching gates refused.
    nonisolated static let notCoachedReason = "not_coached"

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = CoachDeskEndpoints(session: session)
    }

    /// Loads the digest. Call it again to refresh.
    ///
    /// A read that succeeds drops the notes of calls made before it began: the digest it brings
    /// is the one the coach now acts on, and yesterday's « validé » under today's decisions would
    /// read as today's. A call made while it was in flight keeps its note.
    public func load() async {
        let since = nextSerial
        if await read() {
            notes.removeAll { $0.serial < since }
        }
    }

    /// Reads the digest and says whether the server answered with one. An answer a newer read
    /// or a decision superseded still counts: the server had moved past the older notes.
    @discardableResult
    private func read() async -> Bool {
        let ticket = digest.begin()
        do {
            digest.succeed(try await endpoints.digest(), for: ticket)
            return true
        } catch {
            digest.fail(error, for: ticket)
            return false
        }
    }

    /// The outcome of the last call on `athleteUserID`, if one was made.
    public func note(for athleteUserID: String) -> DecisionNote? {
        notes.last { $0.athleteUserID == athleteUserID }?.note
    }

    /// Sends `call` on `decision`. Does nothing while a call on the same athlete is in flight.
    ///
    /// The digest the server answers with replaces the one shown, so the decided proposal leaves
    /// the list. A proposal that no longer waits (decided elsewhere, or past its hour) reads the
    /// digest again and leaves no note: there is nothing for the coach to do.
    public func decide(_ call: DigestCall, on decision: DigestDecision) async {
        let athlete = decision.athleteUserID
        guard !deciding.contains(athlete) else {
            return
        }
        deciding.insert(athlete)
        defer { deciding.remove(athlete) }
        do {
            let outcome = try await endpoints.decide(call, for: athlete)
            digest.store(outcome.digest)
            record(.decided(outcome.decision, name: decision.name), for: athlete)
        } catch {
            guard !error.isCancellation else {
                return
            }
            switch Self.refusal(of: error) {
            case .nothingPending:
                forget(athlete)
                await read()
            case .notCoached:
                record(.notCoached(name: decision.name), for: athlete)
                await read()
            case .conflict:
                record(.conflict(name: decision.name), for: athlete)
            case .other:
                record(.failed(name: decision.name), for: athlete)
            }
        }
    }

    /// Tells the server the coach opened `athleteUserID` from here, which counts as acting on the
    /// brief's item about them. The count is the server's bookkeeping: a failure leaves the room
    /// the coach opened exactly as it is, so nothing is shown for it.
    public func opened(_ athleteUserID: String) async {
        do {
            try await endpoints.opened(athleteUserID)
        } catch {
            return
        }
    }

    /// How the server refused a decision: shared by Aujourd'hui and the decision push's actions, so
    /// both say the same thing about one `409`.
    enum Refusal: Equatable, Sendable {
        case nothingPending
        case notCoached
        case conflict
        case other
    }

    /// Classifies a refused decision by its status and `details.reason`.
    nonisolated static func refusal(of error: AccountError) -> Refusal {
        guard let apiError = error.apiError else {
            return .other
        }
        if apiError.isConflict {
            return .conflict
        }
        guard case .server(let refusal) = apiError else {
            return .other
        }
        switch refusal.reason {
        case nothingPendingReason: return .nothingPending
        case notCoachedReason: return .notCoached
        default: return .other
        }
    }

    private func record(_ note: DecisionNote, for athleteUserID: String) {
        forget(athleteUserID)
        notes.append(DecisionRecord(athleteUserID: athleteUserID, note: note, serial: nextSerial))
        nextSerial += 1
    }

    private func forget(_ athleteUserID: String) {
        notes.removeAll { $0.athleteUserID == athleteUserID }
    }
}
