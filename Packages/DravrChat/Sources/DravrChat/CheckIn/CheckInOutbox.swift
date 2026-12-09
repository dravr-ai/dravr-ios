// ABOUTME: The one answer on its way to the server: kept on disk, sent at once, sent again until the server holds it.
// ABOUTME: A queued answer survives a relaunch; the day has one answer, so a new tap replaces the one still waiting.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import DravrPlan
public import Foundation

/// How a try at sending the pending answer ended.
public enum CheckInOutcome: Equatable, Sendable {
    /// The server holds the answer; its card is in the thread.
    case delivered(StoredCheckIn)
    /// It has not reached the server and will be sent again: offline, the server unavailable, no
    /// session at the moment, or an account waiting on its standing (pending, suspended, or terms
    /// to accept).
    case queued
    /// The day already has an answer the athlete can no longer change, so the one that waited was
    /// dropped and nothing was sent.
    case settled(StoredCheckIn)
    /// The answer waited past midnight. The server files an answer under the day it arrives, so
    /// sending it would have answered the new day with the old day's words; it was dropped.
    case expired
    /// The server refused the answer, and sending it again would not change that.
    case rejected(APIError)
}

/// Gives the day's answer to the server and keeps it until the server has it.
///
/// A lock-screen action answers while the phone may be offline, so an answer is written to
/// storage before it is sent and only forgotten once the server holds it. The server takes one
/// answer a day and changes it for fifteen minutes, so at most one answer waits: a newer tap
/// replaces it, and goes as a change when the earlier one was already given. A route that carries
/// no date files an answer under the athlete's day at receipt, so an answer that waited until the
/// next day is dropped, never sent as that day's.
///
/// ```swift
/// let outbox = CheckInOutbox(service: LiveCheckInService(session: session), storage: storage)
/// let outcome = await outbox.submit(answer, editing: nil, userID: user.id)
/// ```
public actor CheckInOutbox {
    private let service: any CheckInService
    private let storage: any CheckInOutboxStorage
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private var held: PendingCheckIn?
    private var isLoaded = false
    private var isFlushing = false

    /// Creates the outbox over the check-in routes and the place a waiting answer is kept.
    ///
    /// `calendar` tells when the device's day turns over; the server's own day, read before an
    /// answer that waited past that moment is sent, decides whether the answer is out of date.
    public init(
        service: any CheckInService, storage: any CheckInOutboxStorage, now: @escaping @Sendable () -> Date = { .now },
        calendar: Calendar = .current
    ) {
        self.service = service
        self.storage = storage
        self.now = now
        self.calendar = calendar
    }

    /// The answer waiting to be sent for `userID`, `nil` when there is none.
    public func pending(for userID: String) async -> PendingCheckIn? {
        await load()
        return held?.userID == userID ? held : nil
    }

    /// Keeps `answer` and tries to send it.
    ///
    /// - Parameters:
    ///   - answer: What the athlete answered.
    ///   - editing: The id of the stored answer it changes; `nil` for the day's first. A waiting
    ///     answer keeps its own, so a replacement of a queued first answer is still a first one.
    ///   - userID: The signed-in athlete.
    /// - Returns: How the try ended; `.queued` when the answer waits for the next one.
    public func submit(_ answer: CheckInAnswer, editing: String?, userID: String) async -> CheckInOutcome {
        await load()
        let target: String?
        if let waiting = held, waiting.userID == userID {
            target = waiting.editing
        } else {
            target = editing
        }
        await keep(PendingCheckIn(userID: userID, answer: answer, editing: target, queuedAt: now()))
        return await flush(userID: userID) ?? .queued
    }

    /// Tries to send the waiting answer of `userID`; `nil` when none waits or a try is under way.
    ///
    /// An answer left by another account is dropped, never sent as this one's.
    @discardableResult
    public func flush(userID: String) async -> CheckInOutcome? {
        await load()
        guard !isFlushing else {
            return nil
        }
        isFlushing = true
        defer { isFlushing = false }
        var last: CheckInOutcome?
        while let record = held {
            guard record.userID == userID else {
                await keep(nil)
                return last
            }
            let outcome = await send(record)
            if outcome == .queued {
                return outcome
            }
            last = outcome
            if held == record {
                await keep(nil)
            } else if let newer = held, newer.editing == nil, case .delivered(let stored) = outcome {
                // The athlete answered again while the first was on its way: the day has an
                // answer now, so the newer one is a change of it.
                await keep(
                    PendingCheckIn(
                        userID: newer.userID, answer: newer.answer, editing: stored.id, queuedAt: newer.queuedAt))
            }
        }
        return last
    }

    private func send(_ record: PendingCheckIn) async -> CheckInOutcome {
        if let late = await lateness(of: record) {
            return late
        }
        do {
            if let id = record.editing {
                return .delivered(try await service.change(id, to: record.answer))
            }
            return .delivered(try await service.answer(record.answer))
        } catch {
            return await outcome(of: error, sending: record, reconciling: true)
        }
    }

    /// Whether `record` waited past its day: `.expired` when the device's day has turned since it
    /// was given and the server's day is after the one it was given on, `.queued` when the server
    /// cannot say, `nil` when it can be sent.
    ///
    /// The server is asked only after the device's midnight: an answer sent straight away needs no
    /// check, and a server whose day is still the answer's (an athlete whose account is behind the
    /// device's zone) files it under that day.
    private func lateness(of record: PendingCheckIn) async -> CheckInOutcome? {
        let givenOn = calendar.startOfDay(for: record.queuedAt)
        guard calendar.startOfDay(for: now()) > givenOn else {
            return nil
        }
        do {
            let serverDay = try await service.today().date
            return serverDay > CivilDate(givenOn, in: calendar.timeZone) ? .expired : nil
        } catch {
            return await outcome(of: error, sending: record, reconciling: false)
        }
    }

    /// What a refused or failed send means for the answer.
    ///
    /// `reconciling` is false for the second try a reconciliation makes: a conflict there is a
    /// window that closed in between, which the next try finds out from the day.
    private func outcome(
        of error: APIError, sending record: PendingCheckIn, reconciling: Bool
    ) async -> CheckInOutcome {
        switch error {
        case .transport, .signedOut:
            return .queued
        // The refresh in front of the call refused the account: the answer was never sent, and a
        // session kept through the refusal sends it once the account may again.
        case .oauth(let refusal) where refusal.code == .accessDenied:
            return .queued
        default:
            break
        }
        // A 403 for the account's standing (pending, suspended, or terms to accept) keeps the
        // session as a refused refresh does: the answer waits for the account, and the shell
        // that mounts once the account is active again sends it.
        if AccountStanding(refusal: error, user: nil) != nil {
            return .queued
        }
        guard let status = error.status else {
            return .rejected(error)
        }
        if status == HTTPConflict.conflict || (status == HTTPConflict.notFound && record.editing != nil) {
            return reconciling ? await reconcile(record) : .queued
        }
        if status >= HTTPConflict.serverErrors || status == HTTPConflict.tooManyRequests || error.isUnauthorized {
            return .queued
        }
        return .rejected(error)
    }

    /// The day already has an answer. Within its window the waiting answer changes it, as the
    /// athlete's latest tap wins; after it, the one that stands stays.
    private func reconcile(_ record: PendingCheckIn) async -> CheckInOutcome {
        do {
            guard let existing = try await service.today().answer else {
                return .queued
            }
            guard existing.isEditable(at: now()) else {
                return .settled(existing)
            }
            return .delivered(try await service.change(existing.id, to: record.answer))
        } catch {
            return await outcome(of: error, sending: record, reconciling: false)
        }
    }

    private func load() async {
        guard !isLoaded else {
            return
        }
        isLoaded = true
        // A file that cannot be read holds nothing the athlete can recover: it is replaced by
        // the next answer.
        held = try? await storage.load()
    }

    /// Holds `pending`, and keeps it on disk. A failed write leaves it held in memory only: it is
    /// then lost only if the app is killed before the server has it.
    private func keep(_ pending: PendingCheckIn?) async {
        held = pending
        try? await storage.save(pending)
    }
}

/// The statuses the outbox tells apart.
private enum HTTPConflict {
    static let notFound = 404
    static let conflict = 409
    static let tooManyRequests = 429
    static let serverErrors = 500
}
