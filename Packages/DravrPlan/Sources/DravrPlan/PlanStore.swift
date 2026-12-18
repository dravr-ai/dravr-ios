// ABOUTME: The observable plan for SwiftUI: the last snapshot and whether a read is under way or failed.
// ABOUTME: Reads the week asked for, else the one holding the server's today, and reads again at the athlete's midnight.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import DravrFoundation
public import Foundation
import OSLog
public import Observation

extension LogCategory {
    /// The athlete's plan reads.
    static let plan = LogCategory(rawValue: "plan")
}

/// Where the plan store stands.
public enum PlanLoadState: Equatable, Sendable {
    /// Nothing was asked for yet.
    case idle
    /// A read is under way. ``PlanStore/snapshot`` still holds the previous answer, if any.
    case loading
    /// ``PlanStore/snapshot`` is the server's last answer.
    case loaded
    /// The last read failed. ``PlanStore/snapshot`` still holds the answer before it, if any.
    case failed(APIError)
}

/// The athlete's plan, for the views that show it.
///
/// ```swift
/// @State private var plan: PlanStore
///
/// var body: some View {
///     content(plan.snapshot, plan.state)
///         .task { await plan.load() }
///         .refreshable { await plan.refresh() }
/// }
/// ```
///
/// A failed refresh keeps the snapshot it could not replace, so a view shows the plan it had and
/// says the refresh failed, instead of emptying the screen.
///
/// The week read is the one holding the athlete's today, until a view asks for another with
/// ``show(week:)``: the Week view's pages, or the week a plan card's later weeks start on. Every
/// later read, a refresh or the athlete's midnight, reads the week asked for.
///
/// The store reads only when asked, so a snapshot's today stays the day it was read on. The view
/// that shows it keeps it current two ways: ``followMidnight()`` reads again when the athlete's
/// day turns, at midnight in the zone the server computes it in, and ``follow(_:on:)`` reads
/// again after each notification that can leave a held today stale (the app coming back to the
/// foreground, after a night the app spent suspended):
///
/// ```swift
/// .task(id: plan.timeZone) { await plan.followMidnight() }
/// .task { await plan.follow([UIApplication.willEnterForegroundNotification]) }
/// ```
@MainActor
@Observable
public final class PlanStore {
    /// The last answer, or `nil` before the first one.
    public private(set) var snapshot: PlanSnapshot?
    /// Whether a read is under way, succeeded or failed.
    public private(set) var state = PlanLoadState.idle
    /// The Monday of the week asked for with ``show(week:)``; `nil` asks for the week holding the
    /// athlete's today, which a read follows to the server's today.
    public private(set) var askedWeek: CivilDate?

    private let reader: any PlanReading
    private let clock: any PlanClock
    /// The read under way, which every ``refresh()`` made meanwhile waits on.
    ///
    /// It is an unstructured task the store owns rather than the first caller's own work, so
    /// the caller going away (a view's `.task` cancelled by a tab switch) does not cancel the read
    /// the other callers are waiting on.
    private var inFlight: Task<Void, Never>?

    /// Creates the store.
    ///
    /// - Parameters:
    ///   - reader: where the plan is read from; ``PlanClient`` in the app.
    ///   - clock: the current instant and the device's zone, which choose the first week asked
    ///     for, and the waits of ``followMidnight()``.
    public init(reader: any PlanReading, clock: any PlanClock = SystemPlanClock()) {
        self.reader = reader
        self.clock = clock
    }

    /// Reads the plan unless an answer is already held. Call it from a view's `.task`.
    public func load() async {
        guard snapshot == nil || state != .loaded else {
            return
        }
        await refresh()
    }

    /// Reads the plan again, and returns once that read has answered.
    ///
    /// A call made while a read is under way waits for that read instead of starting another:
    /// its answer is the one this call would have fetched. So `.refreshable` keeps its spinner
    /// until the plan has arrived, whoever started the read.
    public func refresh() async {
        let read = inFlight ?? startRead()
        await read.value
    }

    /// Reads the week starting on the Monday of `week`, or the week holding the athlete's today
    /// for `nil`, and returns once it has answered. Every later read reads that week too.
    ///
    /// Asking while a read is under way waits for it: the read then reads the week asked last
    /// before it answers, so paging through several weeks quickly shows the last one, never a
    /// week passed over on the way.
    public func show(week: CivilDate?) async {
        askedWeek = week?.mondayOfWeek
        await refresh()
    }

    /// Reads the plan again after each notification named in `triggers`, until the calling task is
    /// cancelled. Call it from a view's `.task`, which cancels it with the view.
    ///
    /// The names are the caller's, because which system events can leave a held today stale is
    /// the platform's to say: the store only promises a read after each, and the reads after a
    /// burst of them join one another as ``refresh()`` calls do.
    ///
    /// - Parameters:
    ///   - triggers: the notifications after which to read again.
    ///   - center: where they are posted; the default centre in the app.
    public func follow(_ triggers: [Notification.Name], on center: NotificationCenter = .default) async {
        await withDiscardingTaskGroup { group in
            for name in triggers {
                group.addTask {
                    for await _ in center.notifications(named: name) {
                        await self.refresh()
                    }
                }
            }
        }
    }

    /// The zone the athlete's day turns in: the last answer's, the account's, else the device's
    /// before any answer. Give it to the `.task(id:)` that runs ``followMidnight()``, so an answer
    /// naming another zone restarts the wait on that zone's midnight.
    public var timeZone: TimeZone {
        snapshot?.timeZone ?? clock.timeZone()
    }

    /// Reads the plan again each time the athlete's day turns, until the calling task is
    /// cancelled. Call it from a view's `.task(id: store.timeZone)`.
    ///
    /// It waits until the start of the day after the held today in ``timeZone``, then reads. When
    /// that instant has already passed, the server's today trails the device's clock (the read
    /// that answered was made just before midnight, the read at midnight failed, or the device's
    /// clock runs ahead), so it waits a minute before reading again, doubling the wait each time
    /// the held today still trails, up to an hour.
    public func followMidnight() async {
        var retry = Self.midnightRetry
        while !Task.isCancelled {
            let now = clock.now()
            let midnight = (snapshot?.today ?? clock.today()).adding(days: 1).start(in: timeZone)
            let trailing = midnight <= now
            do {
                try await clock.sleep(until: trailing ? now.addingTimeInterval(retry) : midnight)
            } catch {
                return
            }
            retry = trailing ? min(retry * 2, Self.midnightRetryLimit) : Self.midnightRetry
            await refresh()
        }
    }

    /// The first wait of ``followMidnight()`` while the server's today trails the device's clock.
    static let midnightRetry: TimeInterval = 60
    /// The longest such wait.
    static let midnightRetryLimit: TimeInterval = 3_600

    private func startRead() -> Task<Void, Never> {
        state = .loading
        let read = Task {
            await self.complete()
        }
        inFlight = read
        return read
    }

    private func complete() async {
        var outcome: Result<PlanSnapshot, APIError>
        var asked: CivilDate?
        // A week asked for while the read was under way is read before the read answers.
        repeat {
            asked = askedWeek
            do {
                outcome = .success(try await read(week: asked))
            } catch {
                outcome = .failure(error)
            }
        } while asked != askedWeek
        inFlight = nil
        switch outcome {
        case .success(let next):
            snapshot = next
            state = .loaded
        case .failure(let error):
            settle(after: error)
        }
    }

    private func settle(after error: APIError) {
        if case .transport(.cancelled) = error {
            // URL loading cancelled the request without the server answering. Nothing failed, so the
            // state returns to what the held answer says, and the next load reads again.
            state = snapshot == nil ? .idle : .loaded
            return
        }
        state = .failed(error)
        Log.logger(.plan).error("plan read failed: \(error.logLabel, privacy: .public)")
    }

    /// Reads the season and the week starting on `week`, together; for `nil`, the week holding
    /// the athlete's today.
    private func read(week: CivilDate?) async throws(APIError) -> PlanSnapshot {
        let span = CalendarSpan.week(containing: week ?? snapshot?.today ?? clock.today())
        let reader = reader
        let (season, calendar) = await withTaskGroup(of: Part.self) { group in
            group.addTask {
                .season(await Self.attempt { () async throws(APIError) in try await reader.trainingPlan() })
            }
            group.addTask {
                .calendar(await Self.attempt { () async throws(APIError) in try await reader.calendar(span) })
            }
            var season: Result<TrainingPlanResponse, APIError>?
            var calendar: Result<CalendarResponse, APIError>?
            for await part in group {
                switch part {
                case .season(let result): season = result
                case .calendar(let result): calendar = result
                }
            }
            return (season, calendar)
        }
        // Both tasks always report; a missing part can only mean the group was torn down.
        guard let season, let calendar else {
            throw .transport(.cancelled)
        }
        // A week asked by its Monday is that week whatever the server's today; only the week
        // holding today follows it.
        let days = try calendar.get()
        return PlanSnapshot(
            season: try season.get().plan, calendar: week == nil ? try await anchored(days, asked: span) : days)
    }

    /// `calendar` when it covers the week of the server's today, otherwise that week read again.
    ///
    /// The first span is chosen from the device's day. The athlete's day is the server's, and
    /// the two differ around midnight and whenever the phone is in another zone than the
    /// account, which across a Sunday night is another week. Each re-read follows the today it
    /// answered, so the athlete's midnight passing during a re-read is followed too; the bound
    /// only stops a server whose today never falls in the span it answers from reading forever,
    /// and then the last answer stands.
    private func anchored(_ calendar: CalendarResponse, asked span: CalendarSpan) async throws(APIError)
        -> CalendarResponse
    {
        var answer = calendar
        var asked = span
        for _ in 0..<Self.reanchorLimit {
            let week = CalendarSpan.week(containing: answer.today)
            guard week != asked else {
                return answer
            }
            asked = week
            answer = try await reader.calendar(week)
        }
        return answer
    }

    /// How many times one refresh reads the calendar again to follow the server's today.
    private static let reanchorLimit = 3

    private enum Part: Sendable {
        case season(Result<TrainingPlanResponse, APIError>)
        case calendar(Result<CalendarResponse, APIError>)
    }

    private nonisolated static func attempt<Value: Sendable>(
        _ read: () async throws(APIError) -> Value
    ) async -> Result<Value, APIError> {
        do {
            return .success(try await read())
        } catch {
            return .failure(error)
        }
    }
}
