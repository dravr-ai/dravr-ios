// swift-tools-version: 6.4
// ABOUTME: Manifest of DravrChat, the thread domain: conversations, rooms, the composed thread and a turn's stream.
// ABOUTME: Depends on DravrAPI; no UI, the feature packages bind to its thread store.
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

let package = Package(
    name: "DravrChat",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "DravrChat", targets: ["DravrChat"])
    ],
    dependencies: [
        .package(path: "../DravrFoundation"),
        .package(path: "../DravrAPI"),
    ],
    targets: [
        .target(
            name: "DravrChat",
            dependencies: [
                .product(name: "DravrAPI", package: "DravrAPI")
            ],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DravrChatTests",
            dependencies: [
                "DravrChat",
                .product(name: "DravrFoundation", package: "DravrFoundation"),
                .product(name: "DravrAPI", package: "DravrAPI"),
            ],
            // Wire captures of a live local server, copied verbatim: every model and stream test
            // reads what the server actually sent.
            resources: [.copy("Fixtures")],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
