// ABOUTME: A PlanReading whose answers a test scripts and can hold back until it says so.
// ABOUTME: Lets the store's loading, failure and re-anchoring paths be reached deterministically.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Synchronization

/// A plan reader that answers from a script.
///
/// A test double. It exists to reach conditions the store has to handle and a server cannot be
/// asked for on demand: a read that is still under way when the test looks, a refresh that
/// fails after a load that worked, a server whose today is in another week than the device's.
/// It answers what the real reads answer, decoded from the same bodies: the calendar read echoes
/// the span it was asked for, as the server does, and a week the captured plan does not hold
/// answers the captured week after it, whose plan says nothing. `PlanClientTests` exercises the live
/// `PlanClient`.
final class ScriptedPlanReader: PlanReading, Sendable {
    struct Script: Sendable {
        /// The athlete's today, on every answer.
        var today = Fixture.capturedToday
        /// The account's zone, on every calendar answer.
        var timeZone = Fixture.capturedTimeZone
        /// The season read's answer: a body, or the failure it throws.
        var season: Result<Body, APIError> = .success(.planWithWeek)
        /// The calendar's body, its span and today rewritten to the read's.
        var calendar = Body.planWithWeek
        /// Failures for the next calendar reads, first in first out, before ``calendar`` answers.
        var calendarFailures: [APIError] = []
        /// The today of the next calendar reads, first in first out, before ``today`` answers:
        /// the athlete's midnight passing between two reads.
        var calendarTodays: [String] = []
        /// The body `GET /api/me/today` answers; its revision is the entity tag it is held by.
        var day = TodayFixture.body()
        /// Failures for the next Today reads, first in first out, before ``day`` answers.
        var dayFailures: [APIError] = []
    }

    /// Which recorded body a read answers with.
    enum Body: Sendable {
        /// The athlete whose plan holds the week of 2026-11-23, as captured: their season, or
        /// the calendar of that week, and of any other week the plan says nothing about.
        case planWithWeek
        /// The account with no active plan, as captured.
        case withoutPlan
    }

    private struct State: Sendable {
        var script: Script
        var spans: [CalendarSpan] = []
        var seasonReads = 0
        var dayReads: [String?] = []
        var held = false
        var waiters: [Int: CheckedContinuation<Void, Never>] = [:]
        var nextWaiter = 0
    }

    private let state: Mutex<State>

    init(_ script: Script = Script()) {
        self.state = Mutex(State(script: script))
    }

    /// The spans the calendar was asked for, in order.
    var spans: [CalendarSpan] {
        state.withLock { $0.spans }
    }

    /// The entity tag each Today read sent, in order; `nil` for a read that held no answer.
    var dayReads: [String?] {
        state.withLock { $0.dayReads }
    }

    /// How many times the season was read.
    var seasonReads: Int {
        state.withLock { $0.seasonReads }
    }

    /// Changes the script.
    func update(_ change: @Sendable (inout Script) -> Void) {
        state.withLock { change(&$0.script) }
    }

    /// Makes every read wait until ``release()``.
    func hold() {
        state.withLock { $0.held = true }
    }

    /// Lets the waiting reads, and every later one, answer.
    func release() {
        let waiters = state.withLock { state in
            state.held = false
            defer { state.waiters = [:] }
            return state.waiters.values
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// How many reads are waiting on ``release()``.
    var waiting: Int {
        state.withLock { $0.waiters.count }
    }

    func trainingPlan() async throws(APIError) -> TrainingPlanResponse {
        state.withLock { $0.seasonReads += 1 }
        try await gate()
        let (today, season) = state.withLock { ($0.script.today, $0.script.season) }
        let chosen = try season.get()
        let body = try Self.text {
            let captured =
                switch chosen {
                case .planWithWeek: try Fixture.capture("planathlete.training-plan")
                case .withoutPlan: try Fixture.capture("training-plan")
                }
            return try Fixture.replacingToday(in: captured, with: today)
        }
        return try Self.decode(TrainingPlanResponse.self, from: body)
    }

    func calendar(_ span: CalendarSpan) async throws(APIError) -> CalendarResponse {
        state.withLock { $0.spans.append(span) }
        try await gate()
        let (today, zone, calendar, failure) = state.withLock { state in
            (
                state.script.calendarTodays.isEmpty ? state.script.today : state.script.calendarTodays.removeFirst(),
                state.script.timeZone,
                state.script.calendar,
                state.script.calendarFailures.isEmpty ? nil : state.script.calendarFailures.removeFirst()
            )
        }
        if let failure {
            throw failure
        }
        let body = try Self.text {
            let captured =
                switch calendar {
                case .planWithWeek:
                    try Fixture.capture(
                        span.first.description == "2026-11-23"
                            ? "planathlete.calendar-this-week" : "planathlete.calendar-next-week")
                case .withoutPlan: try Fixture.capture("calendar")
                }
            let dated = try Fixture.replacing(
                key: "time_zone", in: try Fixture.replacingToday(in: captured, with: today), with: zone)
            let started = try Fixture.replacing(key: "from", in: dated, with: span.first.description)
            return try Fixture.replacing(key: "to", in: started, with: span.last.description)
        }
        return try Self.decode(CalendarResponse.self, from: body)
    }

    /// Answers as the server does: `304` while the tag sent is the current revision's, else the body
    /// and the tag it is held by.
    func today(ifNoneMatch: String?) async throws(APIError) -> TodayAnswer {
        state.withLock { $0.dayReads.append(ifNoneMatch) }
        try await gate()
        let (body, failure) = state.withLock { state in
            (state.script.day, state.script.dayFailures.isEmpty ? nil : state.script.dayFailures.removeFirst())
        }
        if let failure {
            throw failure
        }
        let response = try Self.decode(TodayResponse.self, from: body)
        let tag = "\"\(response.revision)\""
        return ifNoneMatch == tag ? .unchanged : .fresh(response, entityTag: tag)
    }

    /// Waits while the reader is held, and throws as `URLSession` does when the reading task is
    /// cancelled: `PlanClient` reports that as `.transport(.cancelled)`.
    private func gate() async throws(APIError) {
        let id = state.withLock { state in
            defer { state.nextWaiter += 1 }
            return state.nextWaiter
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let waits = state.withLock { state in
                    guard state.held, !Task.isCancelled else {
                        return false
                    }
                    state.waiters[id] = continuation
                    return true
                }
                if !waits {
                    continuation.resume()
                }
            }
        } onCancel: {
            state.withLock { $0.waiters.removeValue(forKey: id) }?.resume()
        }
        if Task.isCancelled {
            throw .transport(.cancelled)
        }
    }

    /// A fixture body; a capture missing from the bundle reads as a body that does not decode.
    private static func text(_ body: () throws -> String) throws(APIError) -> String {
        do {
            return try body()
        } catch {
            throw .decoding(type: "capture", requestID: nil)
        }
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, from body: String) throws(APIError) -> Value {
        do {
            return try Fixture.decode(type, from: body)
        } catch {
            throw .decoding(type: String(describing: type), requestID: nil)
        }
    }
}

/// A clock a test sets.
///
/// A test double. The system clock cannot be asked to be 23:30 on a Sunday in Toronto; this one
/// can. `PlanClockTests` reads the live `SystemPlanClock`.
struct FixedClock: PlanClock {
    let instant: Date
    let zone: TimeZone

    private static let secondsPerYear = 31_536_000

    func now() -> Date {
        instant
    }

    func timeZone() -> TimeZone {
        zone
    }

    /// Waits until the calling task is cancelled: this clock's time never reaches a later instant.
    func sleep(until deadline: Date) async throws {
        guard deadline > instant else {
            return
        }
        // A year outlasts any test's time limit, so the wait ends only by cancellation.
        try await Task.sleep(for: .seconds(Self.secondsPerYear))
        throw CancellationError()
    }
}
