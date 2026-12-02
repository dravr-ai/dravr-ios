// ABOUTME: A transport wrapper that holds back the answer of one chosen request until a test releases it.
// ABOUTME: Fixes the order two overlapping requests answer in, so a test can make the older one arrive last.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization

/// Suspends the held answer until it is opened.
actor AnswerGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// Whether the held request has been answered by the server and is waiting here.
    private(set) var isHolding = false

    func hold() async {
        guard !isOpen else {
            return
        }
        isHolding = true
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        for waiter in waiters {
            waiter.resume()
        }
        waiters.removeAll()
    }
}

/// Forwards every request to the live transport, and keeps the answer of the `heldArrival`-th
/// request to `route` (`METHOD /path`), counted from 1, until `gate` opens.
///
/// A test double. It exists to fix the timing of a race that is otherwise left to chance: two
/// requests to one route overlap and the first one sent answers last. The server answers the held
/// request when it is sent, as it would; only the delivery of that answer to the client waits.
struct HeldTransport: HTTPTransport {
    private let base: URLSessionTransport
    private let gate: AnswerGate
    private let method: String
    private let heldPath: String
    private let heldArrival: Int
    private let arrivals = ArrivalCounter()

    init(base: URLSessionTransport, gate: AnswerGate, route: String, heldArrival: Int) {
        let parts = route.split(separator: " ", maxSplits: 1).map(String.init)
        self.base = base
        self.gate = gate
        self.method = parts.first ?? ""
        self.heldPath = parts.last ?? ""
        self.heldArrival = heldArrival
    }

    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        let isHeld =
            request.httpMethod == method && request.url?.path() == heldPath && arrivals.next() == heldArrival
        let answer = try await base.data(for: request)
        if isHeld {
            await gate.hold()
        }
        return answer
    }

    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse) {
        try await base.bytes(for: request)
    }
}

/// Counts the requests to the held route, across the tasks that send them.
private final class ArrivalCounter: Sendable {
    private let count = Mutex(0)

    /// Records one more arrival and returns its number, from 1.
    func next() -> Int {
        count.withLock {
            $0 += 1
            return $0
        }
    }
}

/// Forwards every request to the live transport, and keeps the `heldArrival`-th request to
/// `route` (`METHOD /path`), counted from 1, from being sent until `gate` opens.
///
/// A test double. It exists to cancel a request at a moment chosen by the test: the task that
/// sent the held request is cancelled while it waits, and the live `URLSession` then ends it as
/// cancelled, as it ends any request of a cancelled task, whatever the server answers.
struct UnsentTransport: HTTPTransport {
    private let base: URLSessionTransport
    private let gate: AnswerGate
    private let method: String
    private let heldPath: String
    private let heldArrival: Int
    private let arrivals = ArrivalCounter()

    init(base: URLSessionTransport, gate: AnswerGate, route: String, heldArrival: Int) {
        let parts = route.split(separator: " ", maxSplits: 1).map(String.init)
        self.base = base
        self.gate = gate
        self.method = parts.first ?? ""
        self.heldPath = parts.last ?? ""
        self.heldArrival = heldArrival
    }

    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        if request.httpMethod == method, request.url?.path() == heldPath, arrivals.next() == heldArrival {
            await gate.hold()
        }
        return try await base.data(for: request)
    }

    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse) {
        try await base.bytes(for: request)
    }
}
