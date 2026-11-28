// swift-tools-version: 6.4
// ABOUTME: Manifest of DravrAPI, the network layer: HTTP transport, hosted sign-in, session and SSE.
// ABOUTME: Depends on DravrFoundation only; the live-server test target exists when DRAVR_LIVE_BASE_URL is set.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import PackageDescription

let strictSettings: [SwiftSetting] = [
    .treatAllWarnings(as: .error),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

var targets: [Target] = [
    .target(
        name: "DravrAPI",
        dependencies: [.product(name: "DravrFoundation", package: "DravrFoundation")],
        swiftSettings: strictSettings
    ),
    .testTarget(
        name: "DravrAPITests",
        dependencies: ["DravrAPI"],
        swiftSettings: strictSettings
    ),
]

// The live suite signs in, restores, refreshes and logs out against a real Dravr server. It is a
// separate target that exists only when DRAVR_LIVE_BASE_URL names that server, so the default
// gate neither runs nor reports it: no test is skipped, disabled or passed without running. Once
// the variable is set the target is built and every test in it fails when the server cannot be
// reached. See Packages/DravrAPI/README.md, "Live tests".
//
// The chat turn test costs one LLM turn per run, so it is compiled in only when DRAVR_LIVE_STREAM=1
// as well: the same reasoning, one level down, with a compilation condition instead of a target
// because it shares the suite's sign-in support.
let liveBaseURLVariable = "DRAVR_LIVE_BASE_URL"
let liveStreamVariable = "DRAVR_LIVE_STREAM"
let liveStreamEnabled = "1"
if let liveBaseURL = Context.environment[liveBaseURLVariable], !liveBaseURL.isEmpty {
    var liveSettings = strictSettings
    if Context.environment[liveStreamVariable] == liveStreamEnabled {
        liveSettings.append(.define(liveStreamVariable))
    }
    targets.append(
        .testTarget(
            name: "DravrAPILiveTests",
            dependencies: ["DravrAPI"],
            swiftSettings: liveSettings
        )
    )
}

let package = Package(
    name: "DravrAPI",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "DravrAPI", targets: ["DravrAPI"])
    ],
    dependencies: [
        .package(path: "../DravrFoundation")
    ],
    targets: targets,
    swiftLanguageModes: [.v6]
)
