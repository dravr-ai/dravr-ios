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
    /// The largest page the conversation list serves. A person in more threads than this sees
    /// the newest ones, which is the order the list is sorted in.
    public static let listPageSize = 200

    /// Where home stands.
    public private(set) var state = HomeState.idle
    /// Why the last read after the first one failed; the home already shown stays.
    public private(set) var refreshError: APIError?

    private let service: any ChatService
    private var isReading = false

    /// Creates the store.
    ///
    /// - Parameter service: the chat routes; `LiveChatService` in the app.
    public init(service: any ChatService) {
        self.service = service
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
        guard !isReading else {
            return
        }
        isReading = true
        defer { isReading = false }
        do {
            let layout = try await resolve()
            state = .loaded(layout)
            refreshError = nil
        } catch {
            if case .loaded = state {
                refreshError = error
            } else {
                state = .failed(error)
            }
        }
    }

    private func resolve() async throws(APIError) -> HomeLayout {
        let list = try await service.conversations(limit: Self.listPageSize, offset: 0)
        guard ThreadHome.threads(in: list).isEmpty else {
            return ThreadHome.layout(list: list, personal: nil)
        }
        return ThreadHome.layout(list: list, personal: try await service.personalConversation())
    }
}
