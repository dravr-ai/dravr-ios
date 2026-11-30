// ABOUTME: The state of a route card's map: loading, drawn or failed, and when a failed map asks Apple Maps again.
// ABOUTME: It retries by itself when the network comes back and when the app returns to the foreground.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    import Observation
    import SwiftUI

    /// What a map request is made for; a change of any field asks again.
    struct RouteMapRequest: Equatable {
        let width: Int
        let height: Int
        let scale: CGFloat
        let isDark: Bool
        /// The loader's retry count, so a retry is a new request even at the same size and theme.
        let attempt: Int
    }

    /// The map of one route card, and when it is fetched again.
    ///
    /// A map that failed (offline, Apple Maps throttled) is asked for again, with no tap, in two
    /// cases: the device's network path comes back online after it was offline, and the app comes
    /// back to the foreground, where a night offline usually ends. Each retry bumps ``attempt``,
    /// which is part of the view's ``RouteMapRequest``, so the view's `.task(id:)` asks again.
    @MainActor
    @Observable
    final class RouteMapLoader {
        /// What the picture shows.
        enum Phase {
            case loading
            case ready(RouteSnapshot)
            case failed
        }

        /// What the picture shows now.
        private(set) var phase = Phase.loading
        /// How many times the map was asked for again after it failed or lost the network.
        private(set) var attempt = 0

        /// Whether the basemap is on the screen.
        var isReady: Bool {
            if case .ready = phase {
                return true
            }
            return false
        }

        /// Whether the last request did not bring the basemap back.
        var isFailed: Bool {
            if case .failed = phase {
                return true
            }
            return false
        }

        /// Asks `snapshotter` for the basemap `request` describes; a picture already shown stays
        /// until the new one lands, and a cancelled request leaves the phase as it was.
        func load(_ request: RouteMapRequest, of route: RouteScene, from snapshotter: any RouteSnapshotting) async {
            guard request.width > 0, request.height > 0 else {
                return
            }
            do {
                let snapshot = try await snapshotter.snapshot(
                    of: route, size: CGSize(width: request.width, height: request.height), scale: request.scale,
                    isDark: request.isDark)
                phase = .ready(snapshot)
            } catch {
                if error != .cancelled {
                    phase = .failed
                }
            }
        }

        /// Asks again each time `statuses` comes back online while the map is not drawn, until the
        /// sequence ends or the calling task is cancelled.
        ///
        /// A request still under way is asked again too: one sent while the device was offline
        /// will fail, so it is replaced rather than waited on.
        func followNetwork(_ statuses: AsyncStream<NetworkPathStatus>) async {
            await NetworkReturn.follow(statuses) {
                if !isReady {
                    retry()
                }
            }
        }

        /// Asks again when the scene comes back to the foreground and the last request failed. A
        /// request still under way is left to answer: the app coming back does not doom it.
        func sceneChanged(from old: ScenePhase, to new: ScenePhase) {
            if Self.isReturnToForeground(from: old, to: new), isFailed {
                retry()
            }
        }

        /// Whether a scene phase change is the app coming back to the foreground: any phase to active.
        static func isReturnToForeground(from old: ScenePhase, to new: ScenePhase) -> Bool {
            new == .active && old != .active
        }

        private func retry() {
            attempt += 1
            phase = .loading
        }
    }
#endif
