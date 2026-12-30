// ABOUTME: The athlete's edits to their own plan: the live plan, one edit at a time, what the last edit did and the way back from it.
// ABOUTME: Undo is offered only when it puts back exactly what was there; an edit the plan moved under reads the plan again.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import DravrFoundation
import OSLog
public import Observation

/// The athlete's own plan and their edits to it, which land on the live plan at once.
///
/// ```swift
/// @State private var plan = OwnPlanModel(plans: OwnPlanClient(session: session, locale: locale))
/// .task { await plan.load() }
/// Button("Move") { Task { await plan.move(session, to: friday) } }
/// ```
@MainActor
@Observable
public final class OwnPlanModel {
    /// What an edit did, as the line under the week says it.
    public enum Change: Equatable, Sendable {
        /// The session moved to `date`.
        case moved(title: String, date: CivilDate)
        /// The session became a rest day.
        case rested(title: String)
        /// The session was rewritten.
        case rewritten(title: String)
        /// The session was removed.
        case removed(title: String, date: CivilDate)
    }

    /// Why an edit wrote nothing.
    public enum Refusal: Equatable, Sendable {
        /// The plan changed since it was read. It was read again.
        case planChanged
        /// The date asked for holds as many sessions as a date can.
        case dateFull(CivilDate)
        /// The date asked for is before the athlete's today.
        case pastDate
        /// The session is its date's only entry: it can become a rest day, not be removed.
        case lastSession
        /// Anything else, the network included.
        case failed(APIError)
    }

    /// The way back from an edit.
    private enum Undo {
        case move(SessionReference, origin: CivilDate)
        case restore(SessionReference)
    }

    /// The plan as last read or written; `nil` until one read answers.
    public private(set) var plan: OwnPlan?
    /// Why the last read failed, until one answers.
    public private(set) var loadError: APIError?
    /// What the last edit did, until the next one or its undo.
    public private(set) var change: Change?
    /// Why the last edit wrote nothing, until the next one starts.
    public private(set) var refusal: Refusal?
    /// Whether an edit is on its way. One runs at a time.
    public private(set) var isWorking = false

    /// Whether the refusal is of an undo, not of an edit.
    public private(set) var hasFailedUndo = false

    /// How many times an edit changed the plan, or found it changed. What is drawn from other reads of
    /// the plan is read again when it moves; a plain ``load()`` leaves it.
    public private(set) var revision = 0

    private var undo: Undo?
    /// Bumped by each edit, so a read that started before one never shows the plan as it was.
    private var generation = 0
    private let plans: any OwnPlanEditing

    /// Creates the model.
    ///
    /// - Parameter plans: the own-plan routes.
    public init(plans: any OwnPlanEditing) {
        self.plans = plans
    }

    /// The most entries a date holds, the server's `MAX_SESSIONS_PER_DATE`.
    public static let sessionsPerDate = 5

    /// Whether the last edit can be undone.
    public var canUndo: Bool {
        undo != nil && !isWorking
    }

    /// Reads the plan. A read that fails keeps the plan it could not replace.
    public func load() async {
        let started = generation
        do {
            let read = try await plans.ownPlan()
            guard started == generation else {
                return
            }
            plan = read
            loadError = nil
        } catch {
            guard started == generation, error != .transport(.cancelled) else {
                return
            }
            Log.logger(.plan).error("own plan read failed: \(error.logLabel, privacy: .public)")
            loadError = error
        }
    }

    /// The session Today shows on `date`, ready to open: from the plan held, else from the plan read
    /// again. `nil` when that read fails (``loadError``), or when the plan holds another session there
    /// by now, which is said as a refused edit is (``Refusal/planChanged``).
    public func open(_ shown: TodaySession, on date: CivilDate) async -> OpenedSession? {
        forgetRefusal()
        if let held = plan?.opened(shown, on: date) {
            return held
        }
        await load()
        guard loadError == nil, let plan else {
            return nil
        }
        guard let read = plan.opened(shown, on: date) else {
            refusal = .planChanged
            revision += 1
            return nil
        }
        return read
    }

    /// Moves `session` to `date`. Undone by moving it back.
    public func move(_ session: PlanDay, to date: CivilDate) async {
        await edit(.moved(title: session.workout, date: date)) { plans throws(APIError) in
            try await plans.move(SessionReference(session), to: date, from: .sheet)
        } undo: { after in
            // The server puts a moved session after the entries its new date holds.
            guard let origin = session.date.civil,
                let moved = after.sessions(on: date).last, moved.workout == session.workout
            else {
                return nil
            }
            return .move(SessionReference(moved), origin: origin)
        }
    }

    /// Makes `session` a rest day.
    public func rest(_ session: PlanDay) async {
        await rewrite(session, as: .rest, change: .rested(title: session.workout))
    }

    /// Writes `day` over `session`.
    public func write(_ day: HandWrittenDay, over session: PlanDay) async {
        await rewrite(session, as: day, change: .rewritten(title: session.workout))
    }

    /// Clears why the last edit wrote nothing, as a session is opened afresh.
    public func forgetRefusal() {
        refusal = nil
        hasFailedUndo = false
    }

    /// Removes `session`. The server keeps nothing to put back, so there is no undo: ask first.
    public func remove(_ session: PlanDay) async {
        guard let date = session.date.civil else {
            return
        }
        await edit(.removed(title: session.workout, date: date)) { plans throws(APIError) in
            try await plans.remove(SessionReference(session))
        } undo: { _ in
            nil
        }
    }

    /// Puts back what the last edit changed.
    public func undoLast() async {
        guard let undo, !isWorking else {
            return
        }
        await edit(nil) { plans throws(APIError) in
            switch undo {
            case .move(let session, let origin): try await plans.move(session, to: origin, from: .undo)
            case .restore(let session): try await plans.restore(session)
            }
        } undo: { _ in
            nil
        }
    }

    private func rewrite(_ session: PlanDay, as day: HandWrittenDay, change: Change) async {
        // A restore goes back to before the athlete's first edit of the session, and takes out one they
        // added. After an earlier edit it would undo that one too, so none is offered.
        let isUntouched = session.edited == nil && !session.isAdded
        await edit(change) { plans throws(APIError) in
            try await plans.write(day, over: SessionReference(session))
        } undo: { after in
            isUntouched ? after.session(at: session.address).map { .restore(SessionReference($0)) } : nil
        }
    }

    /// Sends one edit and takes the plan it answers with. A refused edit keeps the last change and its
    /// undo when the plan did not move under it.
    private func edit(
        _ change: Change?,
        send: (any OwnPlanEditing) async throws(APIError) -> OwnPlan,
        undo wayBack: (OwnPlan) -> Undo?
    ) async {
        guard !isWorking else {
            return
        }
        isWorking = true
        refusal = nil
        hasFailedUndo = false
        generation += 1
        defer { isWorking = false }
        do {
            let after = try await send(plans)
            generation += 1
            plan = after
            loadError = nil
            self.change = change
            undo = wayBack(after)
            revision += 1
        } catch {
            generation += 1
            guard error != .transport(.cancelled) else {
                return
            }
            Log.logger(.plan).error("own plan edit failed: \(error.logLabel, privacy: .public)")
            let refused = Self.refusal(error, of: change)
            refusal = refused
            hasFailedUndo = change == nil
            if refused == .planChanged {
                self.change = nil
                undo = nil
                await load()
                revision += 1
            }
        }
    }

    private static func refusal(_ error: APIError, of change: Change?) -> Refusal {
        guard case .server(let refused) = error else {
            return .failed(error)
        }
        if refused.reason == "date_full", case .moved(_, let date) = change {
            return .dateFull(date)
        }
        return switch refused.reason {
        case "session_moved", "no_plan", "no_plan_week", "nothing_to_restore": .planChanged
        case "past_date": .pastDate
        case "last_session": .lastSession
        default: .failed(error)
        }
    }
}
