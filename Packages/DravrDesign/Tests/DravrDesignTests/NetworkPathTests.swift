// ABOUTME: The network path boundary: which system statuses count as online, when a run of statuses is a return.
// ABOUTME: Also asks the live NWPathMonitor watcher for the device's current path, which it must report first.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Network
import Testing

@testable import DravrDesign

@Suite("The network path")
struct NetworkPathTests {
    @Test(
        "only a satisfied path is online",
        arguments: [
            (NWPath.Status.satisfied, NetworkPathStatus.online), (.unsatisfied, .offline),
            (.requiresConnection, .offline),
        ])
    func systemStatus(status: NWPath.Status, expected: NetworkPathStatus) {
        #expect(NWPathMonitorWatcher.status(of: status) == expected)
    }

    @Test(
        "a return is online after offline, and the first status is never one",
        arguments: [
            (NetworkPathStatus.online, NetworkPathStatus?.some(.offline), true),
            (.online, nil, false), (.offline, nil, false), (.online, .online, false), (.offline, .online, false),
            (.offline, .offline, false),
        ])
    func isReturn(status: NetworkPathStatus, previous: NetworkPathStatus?, expected: Bool) {
        #expect(NetworkReturn.isReturn(of: status, after: previous) == expected)
    }

    @Test("following a run of statuses calls back once per return, and ends with the run")
    func follow() async {
        let (statuses, continuation) = AsyncStream.makeStream(of: NetworkPathStatus.self)
        for status in [NetworkPathStatus.online, .offline, .offline, .online, .online, .offline, .online] {
            continuation.yield(status)
        }
        continuation.finish()
        var returns = 0
        await NetworkReturn.follow(statuses) { returns += 1 }
        #expect(returns == 2)
    }

    @Test("the live watcher reports the device's current path first", .timeLimit(.minutes(1)))
    func liveWatcherReportsTheCurrentPath() async throws {
        var iterator = NWPathMonitorWatcher().statuses().makeAsyncIterator()
        let first = await iterator.next()
        try #require(first != nil)
    }
}
