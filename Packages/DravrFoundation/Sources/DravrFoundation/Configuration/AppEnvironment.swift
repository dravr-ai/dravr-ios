// ABOUTME: The server environments a Dravr build can target: a local Pierre server or the deployed one.
// ABOUTME: The raw value is the spelling the xcconfig files write into each target's Info.plist.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The server environment a build talks to.
///
/// The value is chosen at build time by `Config/Debug.xcconfig` and `Config/Release.xcconfig`
/// (`DRAVR_ENVIRONMENT`), never at run time: one binary always targets one environment.
public enum AppEnvironment: String, Sendable, CaseIterable {
    /// A Pierre server running on the developer's machine or behind a development tunnel.
    case local
    /// The deployed Dravr service.
    case deployed

    /// Whether clear-text HTTP is acceptable for this environment.
    ///
    /// Only `local` allows it, and only towards a loopback host; see ``AppConfiguration``.
    public var allowsLoopbackHTTP: Bool {
        switch self {
        case .local: true
        case .deployed: false
        }
    }
}
