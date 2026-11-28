// ABOUTME: The live-update rules of an open thread, on a clock the test moves by hand.
// ABOUTME: Four-second reads only while a reply is awaited with nothing streaming here, and one read on foreground.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import Synchronization
import Testing

/// What a polling test reads and counts, shared between the test and the polling task.
private final class PollProbe: Sendable {
    private struct State {
        var conditions = LiveConditions(awaitingReply: true, isStreaming: false, isForeground: true)
        var reads = 0
    }

    private let state = Mutex(State())

    var conditions: LiveConditions {
        get { state.withLock { $0.conditions } }
        set { state.withLock { $0.conditions = newValue } }
    }

    var reads: Int {
        state.withLock { $0.reads }
    }

    func read() {
        state.withLock { $0.reads += 1 }
    }
}

@Suite("When an open thread reads the server again")
struct LiveUpdatePolicyTests {
    @Test("the standard cadence is the web client's four seconds")
    func cadence() {
        #expect(LiveUpdatePolicy.standardAwaitingReplyInterval == .seconds(4))
    }

    @Test(
        "a thread polls only while a reply is awaited, nothing streams here and it is in the foreground",
        arguments: [
            (true, false, true, true),
            (false, false, true, false),
            (true, true, true, false),
            (true, false, false, false),
        ])
    func pollDelay(awaiting: Bool, streaming: Bool, foreground: Bool, polls: Bool) {
        let policy = LiveUpdatePolicy(clock: ManualClock())
        let conditions = LiveConditions(awaitingReply: awaiting, isStreaming: streaming, isForeground: foreground)

        #expect(policy.pollDelay(for: conditions) == (polls ? .seconds(4) : nil))
    }

    @Test(
        "only the return to the foreground calls for a read",
        arguments: [(false, true, true), (true, true, false), (true, false, false), (false, false, false)])
    func foregroundRead(was: Bool, now: Bool, reads: Bool) {
        #expect(LiveUpdatePolicy(clock: ManualClock()).readsOnForegroundChange(from: was, to: now) == reads)
    }

    @Test("an awaited reply is read for every four seconds that pass, and no sooner")
    func readsOnCadence() async {
        let clock = ManualClock()
        let probe = PollProbe()
        let policy = LiveUpdatePolicy(clock: clock)
        let polling = Task { await policy.poll(while: { probe.conditions }, read: { probe.read() }) }

        await settle { clock.sleeperCount == 1 }
        clock.advance(by: .seconds(3))
        await settle { false }
        #expect(probe.reads == 0)
        clock.advance(by: .seconds(1))
        #expect(await settle { probe.reads == 1 })
        await settle { clock.sleeperCount == 1 }
        clock.advance(by: .seconds(4))
        #expect(await settle { probe.reads == 2 })

        polling.cancel()
        await polling.value
    }

    @Test("a reply that lands during the wait ends the polling without another read")
    func stopsWhenAnswered() async {
        let clock = ManualClock()
        let probe = PollProbe()
        let policy = LiveUpdatePolicy(clock: clock)
        let polling = Task { await policy.poll(while: { probe.conditions }, read: { probe.read() }) }

        await settle { clock.sleeperCount == 1 }
        probe.conditions = LiveConditions(awaitingReply: false, isStreaming: false, isForeground: true)
        clock.advance(by: .seconds(4))
        await polling.value

        #expect(probe.reads == 0)
        #expect(clock.sleeperCount == 0)
    }

    @Test("cancelling the polling task ends it at once, without a read")
    func cancellation() async {
        let clock = ManualClock()
        let probe = PollProbe()
        let policy = LiveUpdatePolicy(clock: clock)
        let polling = Task { await policy.poll(while: { probe.conditions }, read: { probe.read() }) }

        await settle { clock.sleeperCount == 1 }
        polling.cancel()
        await polling.value

        #expect(probe.reads == 0)
    }

    @Test("a thread that does not call for polling returns at once")
    func noPolling() async {
        let clock = ManualClock()
        let probe = PollProbe()
        probe.conditions = LiveConditions(awaitingReply: true, isStreaming: true, isForeground: true)

        await LiveUpdatePolicy(clock: clock).poll(while: { probe.conditions }, read: { probe.read() })

        #expect(probe.reads == 0)
        #expect(clock.sleeperCount == 0)
    }
}
