// ABOUTME: The observable roster of the coach's page « Athlètes », read a page at a time, and whether the account coaches at all.
// ABOUTME: The roster route refuses a person who coaches no active group with 403, which the shell reads as "not a coach".
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// Whether the signed-in account coaches, as the server says it.
public enum CoachStanding: Equatable, Sendable {
    /// Not known yet: the roster has not answered.
    case unknown
    /// The roster answered: the account coaches at least one active group.
    case coach
    /// The roster refused with 403: no coach access, or no active group to coach.
    case notCoach
    /// The roster could not be read, so the question is open; ``CoachRosterModel/load()`` asks again.
    case unreadable(AccountError)
}

/// What the roster on the coach's page « Athlètes » renders from, and what the shell asks whether the account
/// coaches.
///
/// An account the server does not flag `manages_roster` never reaches this model: it is an
/// athlete's, and the shell shows it no coach UI without asking.
///
/// ```swift
/// @State private var roster = app.makeCoachRosterModel()
/// .task { await roster.load() }
/// switch roster.standing { case .coach: CoachShell(...) case .notCoach: SignedInShell(...) ... }
/// ```
@MainActor
@Observable
public final class CoachRosterModel {
    /// The roster read so far.
    public private(set) var roster = Loadable<Roster>()
    /// Whether the next page is being read.
    public private(set) var isLoadingMore = false
    /// Why the last read of a further page failed; cleared when the next one starts.
    public private(set) var moreError: AccountError?

    private let endpoints: CoachDeskEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = CoachDeskEndpoints(session: session)
    }

    /// Whether the account coaches, from the roster's last answer.
    public var standing: CoachStanding {
        if roster.value != nil {
            return .coach
        }
        guard let error = roster.error else {
            return .unknown
        }
        if error.standing == nil, error.apiError?.refusal != nil {
            return .notCoach
        }
        return .unreadable(error)
    }

    /// Reads the roster's first page. Call it again to refresh; the pages read after it are
    /// dropped, because the roster's order can have moved since.
    public func load() async {
        let ticket = roster.begin()
        do {
            roster.succeed(Roster(try await endpoints.roster(offset: 0)), for: ticket)
        } catch {
            roster.fail(error, for: ticket)
        }
    }

    /// The athlete `userID` names: among those held, else on the pages after them, read for this
    /// lookup alone so the list on screen does not grow under the coach's finger. `nil` when the
    /// roster does not list them, or could not be read that far.
    public func athlete(_ userID: String) async -> RosterAthlete? {
        if roster.value == nil {
            await load()
        }
        if let held = roster.value?.athletes.first(where: { $0.userID == userID }) {
            return held
        }
        var next = roster.value?.nextOffset
        while let offset = next {
            do {
                let page = try await endpoints.roster(offset: offset)
                if let found = page.athletes.first(where: { $0.userID == userID }) {
                    return found
                }
                // An offset that does not move forward would read the same page for ever.
                next = page.nextOffset.flatMap { $0 > offset ? $0 : nil }
            } catch {
                return nil
            }
        }
        return nil
    }

    /// Reads the page after the athletes held. Does nothing before the first page, past the last,
    /// or while a page is being read.
    public func loadMore() async {
        guard let current = roster.value, let offset = current.nextOffset, !isLoadingMore else {
            return
        }
        isLoadingMore = true
        moreError = nil
        defer { isLoadingMore = false }
        do {
            let page = try await endpoints.roster(offset: offset)
            roster.store(editing: { $0 = $0.appending(page) })
        } catch {
            if !error.isCancellation {
                moreError = error
            }
        }
    }
}
