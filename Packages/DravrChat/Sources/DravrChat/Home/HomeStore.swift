// ABOUTME: The observable home of a signed-in person: reads their threads and decides the shell's root from them.
// ABOUTME: A failed first read is a state the shell shows; a failed refresh keeps the home already shown.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// Where home stands.
public enum HomeState: Equatable, Sendable {
    /// Nothing has been read.
    case idle
    /// The first read is in flight.
    case loading
    /// Home is known.
    case loaded(HomeLayout)
    /// The first read failed; nothing is shown but the failure.
    case failed(APIError)
}

/// The person's threads, and so the root of the signed-in shell.
///
/// A member of a group holds a conversation in its room only once one is filed for them: a join
/// typed in a thread files it, but a join with no thread to inherit from (a seat a coach added, a
/// held invite whose filing failed) leaves the membership standing and the room to the app, which
/// the server expects to file it on first open. Each read therefore asks which groups the person
/// is a member of, and opens their room in every one the conversation list holds no row for
/// (`POST /api/chat/groups/{id}/room`, which answers the room already held when there is one)
/// before deciding home, so a member never lands on a home without their group.
///
/// ```swift
/// @State private var home: HomeStore
///
/// var body: some View {
///     content(home.state)
///         .task { await home.load() }
///         .refreshable { await home.refresh() }
/// }
/// ```
///
/// Call it only for an account in good standing: the chat routes answer any other account 401,
/// which ends its session (`RouteAdmission.activeOnly` in DravrAccount).
@MainActor
@Observable
public final class HomeStore {
    /// Where home stands.
    public private(set) var state = HomeState.idle
    /// How many messages of the person's threads they have not read, as the last read counted them.
    public private(set) var unreadCount = 0
    /// Why the last read after the first one failed; the home already shown stays.
    public private(set) var refreshError: APIError?

    private let service: any ChatService
    /// The groups the person is a live member of (`GET /api/groups/mine`), by id.
    private let memberGroupIDs: @Sendable () async throws(APIError) -> [String]
    /// The read under way, which every ``load()`` and ``refresh()`` made meanwhile waits on.
    ///
    /// It is an unstructured task the store owns rather than the first caller's own work, so the
    /// caller going away (the list's `.task` cancelled as the list comes back on screen) does not
    /// cancel the read the other callers wait on, nor turn it into a failure.
    private var inFlight: Task<Void, Never>?
    /// The ticket of ``inFlight``.
    private var inFlightTicket = 0
    /// Counts the reads started. Only the newest read's answer is applied: a refresh that started
    /// before a turn moved the person to another thread answers a list without that thread, and
    /// must not replace the home that ``follow(rotationTo:)`` read after it.
    private var generation = 0

    /// Creates the store.
    ///
    /// - Parameters:
    ///   - service: the chat routes; `LiveChatService` in the app.
    ///   - memberGroupIDs: the ids of the groups the person is a live member of, read from
    ///     `GET /api/groups/mine` (`CoachEndpoints.memberGroups()` in DravrAccount, which this
    ///     package does not link).
    public init(
        service: any ChatService, memberGroupIDs: @escaping @Sendable () async throws(APIError) -> [String]
    ) {
        self.service = service
        self.memberGroupIDs = memberGroupIDs
    }

    /// Reads home for the first time, or again after a failed first read. Does nothing once home
    /// is known: ``refresh()`` reads it again.
    public func load() async {
        switch state {
        case .idle, .failed:
            state = .loading
            await read()
        case .loading, .loaded:
            return
        }
    }

    /// Reads home again, such as when the person pulls the list or returns to the app. A read
    /// already under way is not doubled.
    public func refresh() async {
        guard case .loaded = state else {
            return
        }
        await read()
    }

    private func read() async {
        let read = inFlight ?? startRead()
        await read.value
    }

    private func startRead() -> Task<Void, Never> {
        generation += 1
        let ticket = generation
        let read = Task { await self.complete(ticket: ticket) }
        inFlight = read
        inFlightTicket = ticket
        return read
    }

    private func complete(ticket: Int) async {
        let outcome: Result<HomeRead, APIError>
        do {
            outcome = .success(try await resolve())
        } catch {
            outcome = .failure(error)
        }
        if inFlightTicket == ticket {
            inFlight = nil
        }
        guard ticket == generation else {
            return
        }
        switch outcome {
        case .success(let home):
            show(home)
        case .failure(let error):
            settle(after: error)
        }
    }

    private func settle(after error: APIError) {
        if case .transport(.cancelled) = error {
            // URL loading cancelled the request without the server answering: nothing failed. A
            // first read that never answered is not one either, so the next load reads again.
            if state == .loading {
                state = .idle
            }
            return
        }
        if case .loaded = state {
            refreshError = error
        } else {
            state = .failed(error)
        }
    }

    /// Reads home again after a turn moved the person to `conversationID` (`/reset`, a group
    /// created) and returns that thread's address, for the shell to open in place of the one the
    /// turn ran in; `nil` when the list does not hold it yet, and home is then what the read found.
    /// A failed read keeps the home shown and says why in ``refreshError``. A read already under
    /// way when it starts is superseded: its answer predates the move.
    public func follow(rotationTo conversationID: String) async -> ThreadAddress? {
        generation += 1
        let ticket = generation
        do {
            let list = try await service.conversations(limit: ConversationList.largestPage, offset: 0)
            let home = try await home(of: list)
            if ticket == generation {
                show(home)
            }
            return ThreadHome.address(of: conversationID, in: list)
        } catch {
            if ticket == generation {
                refreshError = error
            }
            return nil
        }
    }

    /// Home as one read found it.
    private struct HomeRead {
        let layout: HomeLayout
        let unreadCount: Int
    }

    private func show(_ home: HomeRead) {
        state = .loaded(home.layout)
        unreadCount = home.unreadCount
        refreshError = nil
    }

    private func resolve() async throws(APIError) -> HomeRead {
        try await home(of: try await listFilingRooms())
    }

    private func home(of list: ConversationList) async throws(APIError) -> HomeRead {
        HomeRead(
            layout: try await layout(of: list),
            unreadCount: ThreadHome.threads(in: list).reduce(0) { $0 + $1.unreadCount })
    }

    /// The conversation list, read again after opening the person's room in every group they are a
    /// member of and the list holds no row for. A row of the group's, archived or not, counts as
    /// held: opening a room the person archived would bring it back.
    private func listFilingRooms() async throws(APIError) -> ConversationList {
        let list = try await service.conversations(limit: ConversationList.largestPage, offset: 0)
        let held = Set(list.conversations.compactMap(\.groupID))
        let unfiled = try await memberGroupIDs().filter { !held.contains($0) }
        guard !unfiled.isEmpty else {
            return list
        }
        for groupID in unfiled {
            _ = try await service.roomConversation(groupID: groupID)
        }
        return try await service.conversations(limit: ConversationList.largestPage, offset: 0)
    }

    /// Home for `list`. A person with no thread listed lands in their personal thread: the one the
    /// server resolves, else one a topic opens now, so the app never opens on an empty home.
    private func layout(of list: ConversationList) async throws(APIError) -> HomeLayout {
        if let layout = ThreadHome.layout(list: list) {
            return layout
        }
        let personal: ThreadAddress =
            if let resolved = try await service.personalThread() {
                ThreadAddress(resolved)
            } else {
                ThreadAddress(try await service.openPersonalTopic())
            }
        return .thread(personal)
    }
}
