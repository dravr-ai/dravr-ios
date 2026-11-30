// ABOUTME: When a route card's map asks Apple Maps again: the network coming back, the app returning to the foreground.
// ABOUTME: A scripted snapshotter fails then answers, since an offline Apple Maps cannot be produced on demand.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    import Synchronization
    import SwiftUI
    import Testing

    @testable import DravrDesign

    /// Stands in for Apple Maps to reach its failure on demand: it fails the first `failures` requests
    /// as the live snapshotter does offline (`.unavailable`), then paints a flat ground as
    /// ``FlatGroundSnapshotter`` does, and counts the requests it was asked.
    private final class ScriptedSnapshotter: RouteSnapshotting {
        private let state: Mutex<(failures: Int, calls: Int)>

        init(failures: Int) {
            state = Mutex((failures: failures, calls: 0))
        }

        var calls: Int {
            state.withLock { $0.calls }
        }

        func snapshot(of route: RouteScene, size: CGSize, scale: CGFloat, isDark: Bool)
            async throws(RouteSnapshotError) -> RouteSnapshot
        {
            let fails = state.withLock { state in
                state.calls += 1
                defer { state.failures -= 1 }
                return state.failures > 0
            }
            if fails {
                throw .unavailable
            }
            return try await FlatGroundSnapshotter().snapshot(of: route, size: size, scale: scale, isDark: isDark)
        }
    }

    @MainActor
    @Suite("The route map, asked again")
    struct RouteMapLoaderTests {
        private static let route = ComponentSamples.routeScene

        private static func request(attempt: Int) -> RouteMapRequest {
            RouteMapRequest(width: 300, height: 225, scale: 2, isDark: false, attempt: attempt)
        }

        /// A loader whose first request failed.
        private static func failedLoader(_ snapshotter: ScriptedSnapshotter) async -> RouteMapLoader {
            let loader = RouteMapLoader()
            await loader.load(request(attempt: loader.attempt), of: route, from: snapshotter)
            return loader
        }

        /// Feeds `statuses` to the loader and waits until it has read them all.
        private static func follow(_ loader: RouteMapLoader, through statuses: [NetworkPathStatus]) async {
            let (stream, continuation) = AsyncStream.makeStream(of: NetworkPathStatus.self)
            statuses.forEach { continuation.yield($0) }
            continuation.finish()
            await loader.followNetwork(stream)
        }

        @Test("a map that failed offline asks again when the network comes back, and draws")
        func networkReturn() async {
            let snapshotter = ScriptedSnapshotter(failures: 1)
            let loader = await Self.failedLoader(snapshotter)
            #expect(loader.isFailed)
            await Self.follow(loader, through: [.offline, .online])
            #expect(loader.attempt == 1)
            #expect(!loader.isFailed && !loader.isReady)
            await loader.load(Self.request(attempt: loader.attempt), of: Self.route, from: snapshotter)
            #expect(loader.isReady)
            #expect(snapshotter.calls == 2)
        }

        @Test("a path that never went offline is not a return, so it asks nothing")
        func noLoss() async {
            let loader = await Self.failedLoader(ScriptedSnapshotter(failures: 1))
            await Self.follow(loader, through: [.online, .online])
            #expect(loader.attempt == 0)
            #expect(loader.isFailed)
        }

        @Test("each return while the map is still missing asks again")
        func everyReturn() async {
            let loader = await Self.failedLoader(ScriptedSnapshotter(failures: 3))
            await Self.follow(loader, through: [.offline, .online, .offline, .online])
            #expect(loader.attempt == 2)
        }

        @Test("a drawn map ignores the network coming back")
        func drawnIgnoresReturn() async {
            let loader = RouteMapLoader()
            await loader.load(Self.request(attempt: 0), of: Self.route, from: ScriptedSnapshotter(failures: 0))
            #expect(loader.isReady)
            await Self.follow(loader, through: [.offline, .online])
            #expect(loader.attempt == 0)
            #expect(loader.isReady)
        }

        @Test(
            "a failed map asks again when the app comes back to the foreground",
            arguments: [ScenePhase.background, .inactive])
        func foreground(from old: ScenePhase) async {
            let loader = await Self.failedLoader(ScriptedSnapshotter(failures: 1))
            loader.sceneChanged(from: old, to: .active)
            #expect(loader.attempt == 1)
            #expect(!loader.isFailed)
        }

        @Test("leaving the foreground asks nothing, nor does a map that is drawn or on its way")
        func noForegroundRetry() async {
            let failed = await Self.failedLoader(ScriptedSnapshotter(failures: 1))
            failed.sceneChanged(from: .active, to: .inactive)
            failed.sceneChanged(from: .inactive, to: .background)
            #expect(failed.attempt == 0)
            let drawn = RouteMapLoader()
            await drawn.load(Self.request(attempt: 0), of: Self.route, from: ScriptedSnapshotter(failures: 0))
            drawn.sceneChanged(from: .background, to: .active)
            #expect(drawn.attempt == 0)
            let loading = RouteMapLoader()
            loading.sceneChanged(from: .background, to: .active)
            #expect(loading.attempt == 0)
        }

        @Test("a retry is a new request at the same size and theme, so the view asks again")
        func retryIsANewRequest() {
            #expect(Self.request(attempt: 0) != Self.request(attempt: 1))
        }

        @Test("a picture of no size is never asked for")
        func noSize() async {
            let snapshotter = ScriptedSnapshotter(failures: 0)
            let loader = RouteMapLoader()
            let empty = RouteMapRequest(width: 0, height: 0, scale: 2, isDark: false, attempt: 0)
            await loader.load(empty, of: Self.route, from: snapshotter)
            #expect(snapshotter.calls == 0)
        }
    }
#endif
