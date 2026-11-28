// swift-tools-version: 6.4
// ABOUTME: Manifest of DravrDesign, the design layer: the generated Boreal tokens, the bundled fonts and the type rules.
// ABOUTME: It depends on no other package; feature packages and the app, widget and watch targets draw with it.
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
    name: "DravrDesign",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "DravrDesign", targets: ["DravrDesign"])
    ],
    targets: [
        .target(
            name: "DravrDesign",
            // Boreal.xcassets is compiled into the bundle's asset catalog; the fonts, their licence
            // texts and fonts.lock.json are copied beside it.
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "DravrDesignTests",
            dependencies: ["DravrDesign"],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
