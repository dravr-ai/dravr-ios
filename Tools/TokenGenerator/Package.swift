// swift-tools-version: 6.4
// ABOUTME: Manifest of TokenGenerator, the host tool that turns the vendored Boreal tokens into DravrDesign's sources.
// ABOUTME: A library holds the pure rendering so it is tested without a process; the executable only reads and writes.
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
    name: "TokenGenerator",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "token-generator", targets: ["token-generator"])
    ],
    targets: [
        .target(
            name: "TokenGeneratorCore",
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "token-generator",
            dependencies: ["TokenGeneratorCore"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "TokenGeneratorCoreTests",
            dependencies: ["TokenGeneratorCore"],
            resources: [.copy("Fixtures")],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
