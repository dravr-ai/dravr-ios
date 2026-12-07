// ABOUTME: Transport doubles for a phone wait: one drops chosen answers after the server gave them, one parks every sleep.
// ABOUTME: Stand for a phone that loses a held request while its owner answers the provider's prompt elsewhere.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation

/// Forwards every request to the live transport, and throws `failure` in place of the answer of
/// the requests to `route` (`METHOD /path`) whose arrival, counted from 1, is in `dropped`.
///
/// A test double. A phone drops a held request when the person leaves the app, after the server
/// received it: the stub server records the request and answers it, and the answer never reaches
/// the sign-in, as on the phone.
struct DroppingTransport: HTTPTransport {
    private let base: URLSessionTransport
    private let method: String
    private let path: String
    private let dropped: Set<Int>
    private let failure: TransportError
    private let arrivals = ArrivalCounter()

    init(base: URLSessionTransport, route: String, dropped: Set<Int>, failure: TransportError) {
        let parts = route.split(separator: " ", maxSplits: 1).map(String.init)
        self.base = base
        self.method = parts.first ?? ""
        self.path = parts.last ?? ""
        self.dropped = dropped
        self.failure = failure
    }

    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        guard request.httpMethod == method, request.url?.path() == path else {
            return try await base.data(for: request)
        }
        let arrival = arrivals.next()
        let answer = try await base.data(for: request)
        if dropped.contains(arrival) {
            throw failure
        }
        return answer
    }

    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse) {
        try await base.bytes(for: request)
    }
}

/// A `Clock` whose every sleep lasts until its task is cancelled, and says when one starts.
///
/// A test double: it holds the pause between two looks at a phone wait open, so a test can read
/// the screen during the pause and end it the way the person's return to the app does.
final class ParkedClock: Clock, Sendable {
    typealias Instant = ImmediateClock.Instant

    /// One element per sleep started.
    let parked: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        (parked, continuation) = AsyncStream.makeStream()
    }

    var now: Instant {
        Instant(offset: .zero)
    }

    var minimumResolution: Duration {
        .zero
    }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        continuation.yield()
        try await Task.sleep(for: .seconds(3_600))
    }
}
