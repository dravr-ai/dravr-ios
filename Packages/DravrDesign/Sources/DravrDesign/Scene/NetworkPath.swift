// ABOUTME: The boundary to the device's network path: whether it can reach the network, as it changes, from NWPathMonitor.
// ABOUTME: A route card that could not fetch its map follows it to ask Apple Maps again once the network comes back.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Network
public import SwiftUI

/// Whether the device has a path to the network.
public enum NetworkPathStatus: Equatable, Sendable {
    /// A request can leave the device.
    case online
    /// No interface can carry a request, or one would first have to be brought up.
    case offline
}

/// Something that reports the device's network path as it changes.
public protocol NetworkPathWatching: Sendable {
    /// The path's status: the current one first, then one per change, until the consuming task is
    /// cancelled.
    func statuses() -> AsyncStream<NetworkPathStatus>
}

/// The system's path monitor. Each call to ``statuses()`` starts its own monitor and stops it when
/// the stream is let go, so a card follows the path only while it waits for a map.
public struct NWPathMonitorWatcher: NetworkPathWatching {
    /// Creates the live watcher.
    public init() {}

    /// The device's path status, read from `NWPathMonitor`'s own asynchronous sequence of paths.
    public func statuses() -> AsyncStream<NetworkPathStatus> {
        AsyncStream { continuation in
            // The monitor is an AsyncSequence the stream drains on its own task, so the monitor
            // needs no dispatch queue and stops when the consumer goes away.
            let follow = Task {
                for await path in NWPathMonitor() {
                    continuation.yield(Self.status(of: path.status))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in follow.cancel() }
        }
    }

    /// The status a path's system status stands for: only a satisfied path is online, since a path
    /// that requires a connection carries nothing until something brings one up.
    static func status(of status: NWPath.Status) -> NetworkPathStatus {
        switch status {
        case .satisfied:
            .online
        case .unsatisfied, .requiresConnection:
            .offline
        @unknown default:
            .offline
        }
    }
}

/// When the network comes back, out of a run of path statuses.
public enum NetworkReturn {
    /// Whether `status`, after `previous`, is the network coming back: online after offline. The
    /// first status is never a return, whatever it says, since nothing was lost before it.
    public static func isReturn(of status: NetworkPathStatus, after previous: NetworkPathStatus?) -> Bool {
        status == .online && previous == .offline
    }

    /// Calls `onReturn` each time `statuses` comes back online after going offline, until the
    /// sequence ends or the calling task is cancelled. It runs on the caller's actor, so
    /// `onReturn` may touch the caller's state.
    ///
    /// ```swift
    /// await NetworkReturn.follow(watcher.statuses()) { retry() }
    /// ```
    public static func follow(_ statuses: AsyncStream<NetworkPathStatus>, onReturn: () -> Void) async {
        var previous: NetworkPathStatus?
        for await status in statuses {
            if isReturn(of: status, after: previous) {
                onReturn()
            }
            previous = status
        }
    }
}

extension EnvironmentValues {
    /// What reports the device's network path to the views that wait on it: the system's monitor
    /// unless a test or a preview says otherwise.
    @Entry public var networkPathWatcher: any NetworkPathWatching = NWPathMonitorWatcher()
}
