// ABOUTME: The state of one thing a model loads from the server: its last value, a load in flight, a failure.
// ABOUTME: A refresh keeps the value already shown, so a screen never empties while it asks again.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// What a model knows about one server document.
///
/// DravrAccount is the account layer: profile, data sources, the coach relationship, notification
/// and routine settings, the account's standing, account deletion. It depends on DravrAPI only
/// and draws nothing: the feature packages and the app render what its models load. Every model
/// here publishes its documents as `Loadable` values:
///
/// ```swift
/// if let cards = model.cards.value { list(cards) }
/// if model.cards.isLoading { ProgressView() }
/// if let error = model.cards.error { retry(error) }
/// ```
///
/// The three members are independent on purpose. After a failed refresh ``value`` still holds
/// what the last successful load returned and ``error`` says why the newer one did not arrive.
/// A load refused for the account's standing fails with ``AccountError/notSent(_:)``: read
/// `error?.standing` to show the waiting or the suspended state.
public struct Loadable<Value: Equatable & Sendable>: Equatable, Sendable {
    /// What the last successful load returned; `nil` until one succeeds.
    public private(set) var value: Value?
    /// Whether a load is in flight.
    public private(set) var isLoading = false
    /// Why the last load failed; cleared when the next one starts.
    public private(set) var error: AccountError?

    /// The number of the newest load. Two loads can overlap (a pull-to-refresh, and the reload a
    /// write ends with), and their answers can arrive in either order: only the newest one's
    /// answer is recorded, so an older answer never replaces a newer one.
    private var generation = 0
    /// The failure shown before the newest load started, put back when that load is cancelled.
    private var errorBeforeLoad: AccountError?

    /// Creates the state of a document nobody has asked for.
    public init() {}

    /// Whether nothing has been loaded and nothing is loading: the moment to call `load()`.
    public var isIdle: Bool {
        value == nil && !isLoading && error == nil
    }

    /// Two states are equal when a screen would show them the same way.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.value == rhs.value && lhs.isLoading == rhs.isLoading && lhs.error == rhs.error
    }

    /// Starts a load and returns its ticket, which ``succeed(_:for:)`` and ``fail(_:for:)`` take.
    /// Starting a load supersedes every load still in flight.
    mutating func begin() -> LoadTicket {
        generation += 1
        errorBeforeLoad = error
        isLoading = true
        error = nil
        return LoadTicket(generation: generation)
    }

    /// Records what the load `ticket` names returned, unless a newer load or a write has started
    /// since.
    mutating func succeed(_ loaded: Value, for ticket: LoadTicket) {
        guard ticket.generation == generation else {
            return
        }
        value = loaded
        isLoading = false
        error = nil
    }

    /// Records why the load `ticket` names failed, unless a newer load or a write has started
    /// since. A cancelled request is not a failure: the screen that asked is gone, so the state
    /// returns to what it was before that load started.
    mutating func fail(_ failure: AccountError, for ticket: LoadTicket) {
        guard ticket.generation == generation else {
            return
        }
        isLoading = false
        error = failure.isCancellation ? errorBeforeLoad : failure
    }

    /// Records the document a write's answer carries: what the server stored, newer than any load
    /// still in flight, whose answer is then ignored.
    mutating func store(_ stored: Value) {
        generation += 1
        value = stored
        isLoading = false
        error = nil
    }

    /// Records a write's answer by applying `edit` to the document shown now, as ``store(_:)``
    /// does. Nothing changes when nothing has loaded, because there is no document to edit.
    mutating func store(editing edit: (inout Value) -> Void) {
        guard var current = value else {
            return
        }
        edit(&current)
        store(current)
    }
}

/// Names one load of a ``Loadable``, so only the newest load's answer is recorded.
struct LoadTicket: Equatable, Sendable {
    let generation: Int
}
