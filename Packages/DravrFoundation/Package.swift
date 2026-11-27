// swift-tools-version: 6.4
// ABOUTME: Manifest of DravrFoundation, the base layer every Dravr target may import.
// ABOUTME: Holds build configuration resolution and the privacy-safe logging entry points.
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
    name: "DravrFoundation",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "DravrFoundation", targets: ["DravrFoundation"])
    ],
    targets: [
        .target(
            name: "DravrFoundation",
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DravrFoundationTests",
            dependencies: ["DravrFoundation"],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
