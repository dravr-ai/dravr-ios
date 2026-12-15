// ABOUTME: The coach's draft card in a private lane: the dates the draft changes, then Proposer (publish) or Plus tard.
// ABOUTME: Reads the subject plan of the coach's thread about the athlete; writes only on the coach's tap, never by itself.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import DravrFoundation
import OSLog
public import Observation

/// The coach's open draft of one athlete's plan, as the private lane's card draws and decides it.
///
/// « Proposer à Léa » publishes the draft: it becomes the athlete's live plan and the server
/// tells them. « Plus tard » sets the proposal aside and writes nothing: the draft stays on the
/// server as the coach left it, the athlete's plan stays as it is, and the card stops offering the
/// answers until the draft changes or the coach opens the thread again. Only a publish writes,
/// and never without a tap.
///
/// ```swift
/// @State private var draft = app.makePlanDraftModel()
/// .task(id: laneKey) { await draft.load(conversationID: workThreadID) }
/// Button("Proposer à Léa") { Task { await draft.publish() } }
/// ```
@MainActor
@Observable
public final class PlanDraftModel {
    /// What the coach's last decision came to, as the card says it.
    public enum Outcome: Equatable, Sendable {
        /// Nothing decided yet.
        case none
        /// The draft is the athlete's plan, and what it did to their calendar.
        case published(CalendarPush)
        /// The proposal was set aside for later: nothing was written, and the draft is kept.
        case setAside
        /// The athlete's plan moved under the draft; « Publier quand même » publishes over it.
        case conflict
        /// The athlete stopped sharing with the coach: nothing can be decided any more.
        case consentRevoked
        /// The athlete has not agreed to Dravr's Terms: nothing can be decided until they do.
        case termsPending
    }

    /// A decision the server refused for a reason the card cannot state itself.
    public enum Failure: Equatable, Sendable {
        /// The publish failed; nothing reached the athlete.
        case publish(APIError)
    }

    /// The last read of the athlete's plan and the draft over it; `nil` before one answered and
    /// once a publish consumed the draft.
    public private(set) var subject: SubjectPlan?
    /// The athlete's name, from the last read.
    public private(set) var athleteName: String?
    /// What the last decision came to.
    public private(set) var outcome = Outcome.none
    /// Why the last decision failed, until the next one starts.
    public private(set) var failure: Failure?
    /// Whether a decision is being sent.
    public private(set) var isWorking = false

    private var conversationID: String?
    /// The changes the coach set aside: a read proposing these same changes keeps them set aside,
    /// and a read proposing others is a new proposal the card offers again.
    private var setAsideChanges: [DraftChange]?
    /// Bumped when a write starts, when it ends and on every change of thread, so a read that
    /// started before or during a write never lands after it and shows the draft as it was.
    private var generation = 0
    private let drafts: any PlanDrafting

    /// Why a refusal names the athlete who stopped sharing (`details.reason`).
    private static let sharingRevoked = "coach_sharing_revoked"
    /// Why a refusal names an athlete who has not agreed to the Terms (`details.reason`).
    private static let owesTerms = "athlete_owes_terms"
    /// The refusal of a publish that found no draft: it was published or discarded elsewhere.
    private static let noDraft = "no_draft"

    /// Creates the model.
    ///
    /// - Parameter drafts: the subject-plan routes.
    public init(drafts: any PlanDrafting) {
        self.drafts = drafts
    }

    /// The dates the open draft changes, as the last read had them.
    public var changes: [DraftChange] {
        subject?.changes ?? []
    }

    /// Whether the card has anything to show: a draft that changes a date, or a decision to say.
    public var isShown: Bool {
        outcome != .none || !changes.isEmpty
    }

    /// Whether « Proposer » and « Plus tard » are on the card: a draft that changes a date, and no
    /// answer that closes it.
    public var offersAnswers: Bool {
        !changes.isEmpty && (outcome == .none || outcome == .conflict)
    }

    /// Whether « Proposer » and « Plus tard » can be pressed: they are offered, and no decision is
    /// on its way.
    public var canDecide: Bool {
        offersAnswers && !isWorking
    }

    /// Reads the athlete's plan and the coach's draft over it, in the coach's thread
    /// `conversationID`. A thread other than the one read before starts the card afresh.
    ///
    /// A read that fails keeps the card as it last was: the lane says its own read failure, and
    /// the next read of the lane reads the draft again.
    public func load(conversationID: String) async {
        if conversationID != self.conversationID {
            self.conversationID = conversationID
            generation += 1
            subject = nil
            athleteName = nil
            outcome = .none
            failure = nil
            setAsideChanges = nil
        }
        let started = generation
        do {
            let read = try await drafts.subjectPlan(conversationID: conversationID)
            guard started == generation else {
                return
            }
            apply(read)
        } catch {
            guard started == generation, error != .transport(.cancelled) else {
                return
            }
            if let closed = Self.closedOutcome(error) {
                outcome = closed
                return
            }
            Log.logger(.plan).error("draft read failed: \(error.logLabel, privacy: .public)")
        }
    }

    /// « Proposer à <athlète> »: publishes the draft. After a conflict it publishes over the
    /// athlete's changes, which is what the button then says.
    public func publish() async {
        guard let conversationID, canDecide else {
            return
        }
        let overwrite = outcome == .conflict
        begin()
        defer { end() }
        do {
            let published = try await drafts.publish(conversationID: conversationID, overwrite: overwrite)
            subject = nil
            outcome = .published(published.calendarPush)
        } catch {
            await settle(error, in: conversationID, failure: Failure.publish)
        }
    }

    /// « Plus tard »: sets the proposal aside without writing anything. The draft stays on the
    /// server; the card says the athlete's plan stays as it is, and offers the answers again when
    /// a read brings different changes or the coach opens the thread anew.
    public func setAside() {
        guard canDecide else {
            return
        }
        setAsideChanges = changes
        failure = nil
        outcome = .setAside
    }

    private func begin() {
        isWorking = true
        failure = nil
        generation += 1
    }

    private func end() {
        isWorking = false
        generation += 1
    }

    /// Takes a read as the card's. A draft that changes dates again after a decision is a new
    /// proposal, so the decision's line gives way to it; a conflict lasts while its draft does.
    private func apply(_ read: SubjectPlan) {
        subject = read
        athleteName = read.athlete.displayName
        switch outcome {
        case .published:
            if !read.changes.isEmpty {
                outcome = .none
            }
        case .setAside:
            if read.changes.isEmpty {
                // The draft was published or discarded elsewhere: a later one is a new proposal.
                setAsideChanges = nil
            } else if read.changes != setAsideChanges {
                outcome = .none
                setAsideChanges = nil
            }
        case .conflict:
            if read.changes.isEmpty {
                outcome = .none
            }
        case .none, .consentRevoked, .termsPending:
            break
        }
    }

    /// The outcome a refusal closes the card with, when it names an athlete the coach may no
    /// longer act for: one who stopped sharing, or one who has not agreed to the Terms.
    private static func closedOutcome(_ error: APIError) -> Outcome? {
        switch error.reason {
        case sharingRevoked: .consentRevoked
        case owesTerms: .termsPending
        default: nil
        }
    }

    /// What a refused decision leaves on the card: the conflict to publish over, the athlete who
    /// stopped sharing or owes the Terms, the draft read again when it is gone, or the failure to
    /// say.
    private func settle(_ error: APIError, in conversationID: String, failure: (APIError) -> Failure) async {
        if error == .transport(.cancelled) {
            return
        }
        if let closed = Self.closedOutcome(error) {
            outcome = closed
            return
        }
        if error.isConflict || error.reason == Self.noDraft {
            if error.isConflict {
                outcome = .conflict
            }
            await reread(conversationID)
            return
        }
        Log.logger(.plan).error("draft decision failed: \(error.logLabel, privacy: .public)")
        self.failure = failure(error)
    }

    /// Reads the draft again after a refusal that changed what it is.
    private func reread(_ conversationID: String) async {
        do {
            apply(try await drafts.subjectPlan(conversationID: conversationID))
        } catch {
            // The refusal is already on the card; the next read of the lane reads the draft again.
            Log.logger(.plan).error("draft read failed: \(error.logLabel, privacy: .public)")
        }
    }
}

extension APIError {
    /// The `details.reason` of a server refusal, when it carries one.
    fileprivate var reason: String? {
        guard case .server(let error) = self else {
            return nil
        }
        return error.reason
    }
}
