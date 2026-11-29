// swift-tools-version: 6.4
// ABOUTME: Manifest of DravrPlan, the plan domain: the training plan and calendar reads and their derivations.
// ABOUTME: Depends on DravrAPI (requests, session), DravrFoundation (logging) and DravrStrings (words); holds no UI.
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
    name: "DravrPlan",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "DravrPlan", targets: ["DravrPlan"])
    ],
    dependencies: [
        .package(path: "../DravrFoundation"),
        .package(path: "../DravrAPI"),
        .package(path: "../DravrStrings"),
    ],
    targets: [
        .target(
            name: "DravrPlan",
            dependencies: [
                .product(name: "DravrFoundation", package: "DravrFoundation"),
                .product(name: "DravrAPI", package: "DravrAPI"),
                .product(name: "DravrStrings", package: "DravrStrings"),
            ],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DravrPlanTests",
            dependencies: [
                "DravrPlan",
                .product(name: "DravrFoundation", package: "DravrFoundation"),
                .product(name: "DravrAPI", package: "DravrAPI"),
            ],
            // Response bodies recorded from a live server, read as they arrived (see Fixture).
            resources: [.copy("Captures")],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
