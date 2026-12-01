// ABOUTME: The observable Today for SwiftUI: the last GET /api/me/today answer, revalidated by its entity tag.
// ABOUTME: Reads again when the app returns, and when the athlete's day turns: at midnight and at the evening the server switches on.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrFoundation
public import Foundation
import OSLog
public import Observation

extension LogCategory {
    /// The athlete's Today reads.
    static let today = LogCategory(rawValue: "today")
}

/// The athlete's Today, for the strip and the sheet that show it.
///
/// ```swift
/// @State private var today: TodayStore
///
/// var body: some View {
///     strip(today.response, today.state)
///         .task { await today.load() }
///         .task(id: today.timeZone) { await today.followDayChange() }
///         .onChange(of: scenePhase) { _, phase in
///             if phase == .active { Task { await today.refresh() } }
///         }
/// }
/// ```
///
/// Which day it shows, and what is planned on it, is the server's: the store holds the answer and
/// asks again. Each ask sends the entity tag of the answer held, so a day that has not changed
/// costs a `304` and no body, and a view that redraws only when ``response`` changed does not
/// redraw for it. A failed read keeps the answer before it, so the strip says the read failed
/// beside the day it still knows.
@MainActor
@Observable
public final class TodayStore {
    /// The last answer, or `nil` before the first one.
    public private(set) var response: TodayResponse?
    /// Whether a read is under way, succeeded or failed.
    public private(set) var state = PlanLoadState.idle

    private let reader: any PlanReading
    private let clock: any PlanClock
    /// The entity tag of ``response``, which the next read sends back.
    private var entityTag: String?
    /// The read under way, which every ``refresh()`` made meanwhile waits on. An unstructured task
    /// the store owns, so a view's `.task` being cancelled does not cancel what others wait on.
    private var inFlight: Task<Void, Never>?

    /// Creates the store.
    ///
    /// - Parameters:
    ///   - reader: where Today is read from; ``PlanClient`` in the app.
    ///   - clock: the current instant, and the waits of ``followDayChange()``.
    public init(reader: any PlanReading, clock: any PlanClock = SystemPlanClock()) {
        self.reader = reader
        self.clock = clock
    }

    /// Reads Today unless an answer is already held. Call it from a view's `.task`.
    public func load() async {
        guard response == nil || state != .loaded else {
            return
        }
        await refresh()
    }

    /// Reads Today again, and returns once that read has answered. A call made while a read is
    /// under way waits for it instead of starting another.
    public func refresh() async {
        let read = inFlight ?? startRead()
        await read.value
    }

    /// The zone the athlete's day turns in: the last answer's, else the device's before any. Give
    /// it to the `.task(id:)` that runs ``followDayChange()``, so an answer naming another zone
    /// restarts the wait on that zone's clock.
    public var timeZone: TimeZone {
        response?.timeZone ?? clock.timeZone()
    }

    /// Reads Today again at each instant the athlete's day can change, until the calling task is
    /// cancelled. Call it from a view's `.task(id: store.timeZone)`.
    ///
    /// The server shows tomorrow from ``eveningHour`` on the athlete's clock and the next civil day
    /// at midnight, so those are the two instants waited for. The rule is the server's; this is
    /// only when to ask it, and a server that moved the hour would be asked late until the app
    /// returns to the foreground, never answered wrongly. When the instant has already passed and
    /// the answer still shows the old day, the read at it was early or failed, so the wait is
    /// retried after a minute, doubling up to an hour.
    public func followDayChange() async {
        var retry = Self.retryFirst
        while !Task.isCancelled {
            let now = clock.now()
            let next = response.flatMap { Self.nextChange(after: now, in: $0) }
            let trailing = next == nil
            do {
                try await clock.sleep(until: next ?? now.addingTimeInterval(retry))
            } catch {
                return
            }
            retry = trailing ? min(retry * 2, Self.retryLimit) : Self.retryFirst
            await refresh()
        }
    }

    /// The local hour from which the server shows tomorrow (`EVENING_FROM_HOUR`, carnet#1859).
    static let eveningHour = 18
    /// The first wait while the held answer's day trails the clock.
    static let retryFirst: TimeInterval = 60
    /// The longest such wait.
    static let retryLimit: TimeInterval = 3_600

    /// The next instant after `now` at which the server's answer can change day: the evening of
    /// the held civil today, then the midnight that ends it; `nil` when both have passed, which
    /// means the held answer is from before the athlete's last turn of the day, and also when the
    /// evening has passed and the answer still shows today.
    static func nextChange(after now: Date, in held: TodayResponse) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = held.timeZone
        let start = held.today.start(in: held.timeZone)
        let evening = calendar.date(bySettingHour: eveningHour, minute: 0, second: 0, of: start)
        let midnight = held.today.adding(days: 1).start(in: held.timeZone)
        // The evening has come and the answer still shows today: the read at it was early or
        // failed, so the answer trails the clock and the caller retries.
        if !held.showsTomorrow, let evening, evening <= now {
            return nil
        }
        return [evening, midnight].compactMap { $0 }.first { $0 > now }
    }

    private func startRead() -> Task<Void, Never> {
        state = .loading
        let held = entityTag
        let read = Task {
            await self.complete(revalidating: held)
        }
        inFlight = read
        return read
    }

    private func complete(revalidating held: String?) async {
        let outcome: Result<TodayAnswer, APIError>
        do {
            outcome = .success(try await reader.today(ifNoneMatch: held))
        } catch {
            outcome = .failure(error)
        }
        inFlight = nil
        switch outcome {
        case .success(.fresh(let next, let tag)):
            // An equal answer is not stored again, so a view reading `response` does not redraw.
            if response != next {
                response = next
            }
            entityTag = tag
            state = .loaded
        case .success(.unchanged):
            state = response == nil ? .idle : .loaded
        case .failure(let error):
            settle(after: error)
        }
    }

    private func settle(after error: APIError) {
        if case .transport(.cancelled) = error {
            // URL loading cancelled the request without the server answering. Nothing failed, so
            // the state returns to what the held answer says, and the next load reads again.
            state = response == nil ? .idle : .loaded
            return
        }
        state = .failed(error)
        Log.logger(.today).error("today read failed: \(error.logLabel, privacy: .public)")
    }
}
