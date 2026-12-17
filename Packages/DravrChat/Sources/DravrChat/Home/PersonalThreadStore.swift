// ABOUTME: The observable personal thread of a person whose other threads live elsewhere in the app: a coach's side « Moi ».
// ABOUTME: Finds the thread without creating it, opens one only when asked to show it, and follows a turn that moved it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// Where a person's own thread stands.
public enum PersonalThreadState: Equatable, Sendable {
    /// Nothing has been read.
    case idle
    /// The thread is being found, or opened.
    case loading
    /// The person has no thread of their own yet; ``PersonalThreadStore/open()`` opens one.
    case absent
    /// The thread.
    case loaded(ThreadAddress)
    /// It could not be found or opened.
    case failed(APIError)
}

/// The person's own thread, whatever other threads they hold.
///
/// ``HomeStore`` decides an athlete's home from every thread they have, so a person in several
/// lands on a list. A coach's rooms are reached from their roster, and their side « Moi » is this
/// one thread: the one the server flags personal, with no list to cross.
///
/// Finding it and opening it are two calls, because opening one for a person who has none writes
/// on the server (the thread, and its agent's welcome): a shell that reads ahead calls ``load()``,
/// and ``open()`` once the person is there to see it.
///
/// ```swift
/// @State private var me = app.makePersonalThreadStore()
/// .task { await me.load() }
/// .task(id: page) { if page == .own { await me.open() } }
/// ```
///
/// Call it only for an account in good standing, as ``HomeStore``.
@MainActor
@Observable
public final class PersonalThreadStore {
    /// Where the thread stands.
    public private(set) var state = PersonalThreadState.idle

    private let service: any ChatService
    /// The read or the opening under way, which a call made meanwhile waits on. Unstructured, so
    /// the caller going away does not cancel what the others wait on.
    private var inFlight: Task<Void, Never>?
    /// The ticket of ``inFlight``.
    private var inFlightTicket = 0
    /// Counts the reads started: only the newest one's answer is applied, so a refresh that began
    /// before a turn moved the thread does not bring the old one back.
    private var generation = 0

    /// Creates the store over the chat routes.
    public init(service: any ChatService) {
        self.service = service
    }

    /// Finds the thread, for the first time, after a failure, or again for a person who had none: the
    /// server gives them one itself, when their first morning brief lands. Creates nothing: a person
    /// with no thread of their own reads as ``PersonalThreadState/absent``.
    public func load() async {
        switch state {
        case .idle, .failed, .absent:
            state = .loading
            await run { [service] () async throws(APIError) in try await Self.find(in: service) }
        case .loading:
            await inFlight?.value
        case .loaded:
            return
        }
    }

    /// Finds the thread, and opens one for a person a fresh look finds none for: opening a topic on a
    /// thread that exists starts it over, after a divider.
    public func open() async {
        await load()
        guard state == .absent else {
            return
        }
        state = .loading
        await run { [service] () async throws(APIError) in ThreadAddress(try await service.openPersonalTopic()) }
    }

    /// Reads again which thread is the person's, such as when they return to the app. What is shown
    /// stays when the read fails or finds none.
    public func refresh() async {
        guard inFlight == nil else {
            return
        }
        switch state {
        case .loaded, .absent: break
        case .idle, .loading, .failed: return
        }
        await run { [service] () async throws(APIError) in try await Self.find(in: service) }
    }

    /// Follows a turn that moved the person to `conversationID`. Their own thread is read again,
    /// and becomes the one the turn opened when the server says it is theirs (`/reset`). Returns
    /// the thread to open over it otherwise (a group created), `nil` when there is none to open.
    public func follow(rotationTo conversationID: String) async -> ThreadAddress? {
        generation += 1
        let ticket = generation
        do {
            let list = try await service.conversations(limit: ConversationList.largestPage, offset: 0)
            let own = Self.listed(in: list)
            if ticket == generation, let own {
                state = .loaded(own)
            }
            return own?.conversationID == conversationID ? nil : ThreadHome.address(of: conversationID, in: list)
        } catch {
            // The thread the turn ran in stays: it holds the turn, and the next refresh reads again.
            return nil
        }
    }

    private func run(_ read: @escaping @Sendable () async throws(APIError) -> ThreadAddress?) async {
        generation += 1
        let ticket = generation
        let task = Task { await self.settle(read, ticket: ticket) }
        inFlight = task
        inFlightTicket = ticket
        await task.value
    }

    private func settle(
        _ read: @Sendable () async throws(APIError) -> ThreadAddress?, ticket: Int
    ) async {
        let outcome: Result<ThreadAddress?, APIError>
        do {
            outcome = .success(try await read())
        } catch {
            outcome = .failure(error)
        }
        // Cleared for an answer ``follow(rotationTo:)`` overtook too, or no later refresh would read.
        if inFlightTicket == ticket {
            inFlight = nil
        }
        guard ticket == generation else {
            return
        }
        switch outcome {
        case .success(.some(let address)):
            state = .loaded(address)
        case .success(.none):
            if state == .loading {
                state = .absent
            }
        case .failure(let error):
            if state == .loading {
                state = .failed(error)
            }
        }
    }

    /// The thread the list flags personal, which carries its agent's title, else the one the
    /// server resolves: it adopts a thread as personal the first time it is asked, and a long list
    /// may not reach it.
    private static func find(in service: any ChatService) async throws(APIError) -> ThreadAddress? {
        let list = try await service.conversations(limit: ConversationList.largestPage, offset: 0)
        if let listed = listed(in: list) {
            return listed
        }
        guard let resolved = try await service.personalConversation() else {
            return nil
        }
        return ThreadAddress(resolved)
    }

    private static func listed(in list: ConversationList) -> ThreadAddress? {
        ThreadHome.threads(in: list).first(where: \.personal).map { ThreadAddress($0) }
    }
}
