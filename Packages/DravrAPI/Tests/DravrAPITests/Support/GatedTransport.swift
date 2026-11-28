// ABOUTME: A transport wrapper that holds requests to one path until a test releases them.
// ABOUTME: Lets a test keep a refresh in flight while other requests fail, to prove the refresh is shared.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation

/// Suspends callers until it is opened, and counts how many arrived.
actor Gate {
    private let holdsOnlyFirst: Bool
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var arrivals = 0

    /// - Parameter holdsOnlyFirst: hold the first caller only, and let every later one through.
    init(holdsOnlyFirst: Bool = false) {
        self.holdsOnlyFirst = holdsOnlyFirst
    }

    func pass() async {
        arrivals += 1
        guard !isOpen, !(holdsOnlyFirst && arrivals > 1) else {
            return
        }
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

/// Forwards to the live transport, after making requests to `heldPath` wait at a gate.
///
/// A test double. It exists to fix the timing of a race that is otherwise left to chance: the
/// refresh request stays in flight until the test has seen every other request fail with a 401.
/// It changes when a request is sent and nothing else; the live transport still sends it.
struct GatedTransport: HTTPTransport {
    let base: URLSessionTransport
    let gate: Gate
    let heldPath: String

    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        if request.url?.path == heldPath {
            await gate.pass()
        }
        return try await base.data(for: request)
    }

    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse) {
        try await base.bytes(for: request)
    }
}

/// Waits until `condition` holds, failing the test when it does not within two seconds.
func eventually(_ condition: () async -> Bool) async throws {
    let attempts = 400
    for _ in 0..<attempts {
        if await condition() {
            return
        }
        try await Task.sleep(for: .milliseconds(5))
    }
    throw TestFailure.conditionNeverHeld
}
