// ABOUTME: A wrapper over the live draft client that holds a publish before it is sent and a read after it is answered.
// ABOUTME: Fixes the order a read and a publish end in: a read answered before the publish reaches the model after it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Synchronization

/// Suspends a held call until it is opened.
actor DraftGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// Whether a held call has reached the gate and is waiting there.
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

/// Forwards every call to the live ``PlanDraftClient``. A publish waits at `publishGate` before it
/// is sent; the `heldRead`-th read, counted from 1, is sent and answered at once, and its answer
/// waits at `readGate` before it reaches the model.
///
/// A test double. It exists to fix the timing of a race that is otherwise left to chance: the
/// coach taps « Proposer » as a new private row arrives, so the lane's read of the draft reaches
/// the server before the publish does and its answer, the draft as it was, reaches the app after.
/// It changes when calls are sent and answered, nothing else: the live client still sends them.
struct HeldDrafts: PlanDrafting {
    let base: PlanDraftClient
    let publishGate: DraftGate
    let readGate: DraftGate
    let heldRead: Int
    private let reads = ReadCounter()

    init(base: PlanDraftClient, publishGate: DraftGate, readGate: DraftGate, heldRead: Int) {
        self.base = base
        self.publishGate = publishGate
        self.readGate = readGate
        self.heldRead = heldRead
    }

    func subjectPlan(conversationID: String) async throws(APIError) -> SubjectPlan {
        let arrival = reads.next()
        let answer = try await base.subjectPlan(conversationID: conversationID)
        if arrival == heldRead {
            await readGate.hold()
        }
        return answer
    }

    func publish(conversationID: String, overwrite: Bool) async throws(APIError) -> PublishedDraft {
        await publishGate.hold()
        return try await base.publish(conversationID: conversationID, overwrite: overwrite)
    }

    func revert(conversationID: String, date: CivilDate) async throws(APIError) -> SubjectPlan {
        try await base.revert(conversationID: conversationID, date: date)
    }
}

/// Counts the reads, across the tasks that send them.
private final class ReadCounter: Sendable {
    private let count = Mutex(0)

    /// Records one more read and returns its number, from 1.
    func next() -> Int {
        count.withLock {
            $0 += 1
            return $0
        }
    }
}

/// Why a wait for a condition gave up.
enum ConditionTimeout: Error {
    case neverHeld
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
    throw ConditionTimeout.neverHeld
}
