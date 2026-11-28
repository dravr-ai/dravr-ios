// swift-tools-version: 6.4
// ABOUTME: Manifest of StringsGenerator, the build tool that turns the vendored string catalogue into Swift.
// ABOUTME: It writes DravrStrings' String Catalog and typed accessors; no app target links it.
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
    name: "StringsGenerator",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "strings-generator", targets: ["strings-generator"])
    ],
    targets: [
        .target(
            name: "StringsGeneratorKit",
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "strings-generator",
            dependencies: ["StringsGeneratorKit"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "StringsGeneratorKitTests",
            dependencies: ["StringsGeneratorKit"],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
