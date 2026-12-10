// swift-tools-version: 6.4
// ABOUTME: Manifest of DravrAccount, the account layer: profile, data sources, coach relationship, settings.
// ABOUTME: Depends on DravrAPI and DravrFoundation; no screen lives here, the feature packages render what it loads.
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
    name: "DravrAccount",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "DravrAccount", targets: ["DravrAccount"])
    ],
    dependencies: [
        .package(path: "../DravrAPI"),
        .package(path: "../DravrFoundation"),
    ],
    targets: [
        .target(
            name: "DravrAccount",
            dependencies: [
                .product(name: "DravrAPI", package: "DravrAPI"),
                .product(name: "DravrFoundation", package: "DravrFoundation"),
            ],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DravrAccountTests",
            dependencies: [
                "DravrAccount",
                .product(name: "DravrAPI", package: "DravrAPI"),
                .product(name: "DravrFoundation", package: "DravrFoundation"),
            ],
            resources: [.copy("Fixtures")],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
