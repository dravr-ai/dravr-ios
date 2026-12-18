// ABOUTME: The observable check-in: the day's state, the answer waiting to be sent, and why one was refused.
// ABOUTME: Sends through the outbox, sends again when the network returns or the app comes back, and counts what the server took.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import DravrDesign
public import DravrPlan
public import Foundation
public import Observation

/// What the check-in screens render from.
///
/// ```swift
/// @State private var checkIn = CheckInStore(userID: user.id, service: service, outbox: outbox)
/// .task { await checkIn.load() }
/// .task { await checkIn.follow(watcher.statuses()) }
/// ```
@MainActor
@Observable
public final class CheckInStore {
    /// The athlete's day, `nil` until read (or when the read failed, which only hides what
    /// the sheet shows beside the form).
    public private(set) var today: CheckInToday?
    /// The answer waiting to be sent, `nil` when there is none.
    public private(set) var pending: PendingCheckIn?
    /// Why the server refused the last answer; `nil` once the athlete gives another.
    public private(set) var rejection: APIError?
    /// How many answers the server has taken since the store was made: the thread reads its new
    /// card when it changes.
    public private(set) var deliveredCount = 0
    /// Whether an answer is being sent.
    public private(set) var isSending = false

    /// The athlete whose day this is.
    public nonisolated let userID: String
    private let service: any CheckInService
    private let outbox: CheckInOutbox
    private let now: @Sendable () -> Date

    /// Creates the store of the signed-in athlete `userID`.
    public init(
        userID: String, service: any CheckInService, outbox: CheckInOutbox,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.userID = userID
        self.service = service
        self.outbox = outbox
        self.now = now
    }

    /// The answer the athlete can still change at the moment, from the server or on its way.
    public var changeable: CheckInAnswer? {
        if let pending {
            return pending.answer
        }
        guard let answer = today?.answer, answer.isEditable(at: now()) else {
            return nil
        }
        return answer.answer
    }

    /// Whether the athlete can answer now: the day has no answer yet and was not answered on a
    /// chat app, or its answer is still within its window. Before the day is read, they can.
    public var canAnswer: Bool {
        guard let today else {
            return true
        }
        return changeable != nil || today.asksAgain
    }

    /// Whether the server says it told the human coach of the answer `answerID` (`coach_alerted`).
    ///
    /// Known for the day's answer, the one the store reads; `false` for any other, and before the
    /// day is read. The answer's words alone never say it: the server tells the coach once a day,
    /// and only when the athlete shares their training with one.
    public func toldCoach(answerID: String) -> Bool {
        guard let answer = today?.answer, answer.id == answerID else {
            return false
        }
        return answer.coachAlerted
    }

    /// Whether `answer`, once the server holds it, tells the human coach: it reports pain, an
    /// illness or a pause, and the coach was not already told today, which the server does once.
    public func tellsCoach(_ answer: CheckInAnswer) -> Bool {
        answer.alertsCoach && today?.answer?.coachAlerted != true
    }

    /// Reads the day and the waiting answer, then sends the waiting answer.
    public func load() async {
        pending = await outbox.pending(for: userID)
        today = try? await service.today()
        await flush()
    }

    /// Sends the waiting answer, if there is one. The outbox is always asked: an answer can wait
    /// there that this store never saw, one given from a notification action while the app was
    /// not open on this screen.
    public func flush() async {
        isSending = true
        defer { isSending = false }
        if let outcome = await outbox.flush(userID: userID) {
            await apply(outcome)
        } else {
            pending = await outbox.pending(for: userID)
        }
    }

    /// Gives `answer`: a change when the day already has one the athlete can still change.
    ///
    /// - Parameters:
    ///   - answer: What the athlete answered.
    ///   - forDate: The day it answers, when the push whose action gave it named one; `nil` for
    ///     the sheet's answer, which is today's.
    /// - Returns: How the try ended. `.queued` is not a failure: the answer is kept and goes by
    ///   itself.
    @discardableResult
    public func submit(_ answer: CheckInAnswer, forDate: CivilDate? = nil) async -> CheckInOutcome {
        rejection = nil
        isSending = true
        defer { isSending = false }
        let editing = today?.answer.flatMap { $0.isEditable(at: now()) ? $0.id : nil }
        let outcome = await outbox.submit(answer, editing: editing, userID: userID, forDate: forDate)
        await apply(outcome)
        return outcome
    }

    /// Sends the waiting answer each time `statuses` says the network came back, until the
    /// calling task is cancelled.
    public func follow(_ statuses: AsyncStream<NetworkPathStatus>) async {
        await NetworkReturn.follow(statuses) {
            Task { await self.flush() }
        }
    }

    private func apply(_ outcome: CheckInOutcome) async {
        switch outcome {
        case .delivered(let stored):
            await hold(stored)
            pending = nil
            deliveredCount += 1
        case .queued:
            pending = await outbox.pending(for: userID)
        case .settled(let existing):
            await hold(existing)
            pending = nil
        case .expired:
            pending = nil
            today = try? await service.today()
        case .rejected(let error):
            pending = nil
            rejection = error
        }
    }

    /// Makes `answer` the day's. A day that was never read (the read failed offline, as it does
    /// for an answer that waited) is read now that the server answers: the thread's card says from
    /// it whether the coach was told, and only the day's read carries its pause and its night.
    private func hold(_ answer: StoredCheckIn) async {
        guard let day = today else {
            // A failed read leaves the day unknown, as at launch: nothing is shown in its place.
            today = try? await service.today()
            return
        }
        today = CheckInToday(
            date: day.date, answer: answer, answeredOnChat: day.answeredOnChat, pause: day.pause,
            lastNight: day.lastNight)
    }
}
