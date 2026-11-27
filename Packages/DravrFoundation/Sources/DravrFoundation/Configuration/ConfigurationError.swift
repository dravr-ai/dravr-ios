// ABOUTME: The ways a build's configuration can be unusable, each naming the offending key or value.
// ABOUTME: Thrown by AppConfiguration so a misconfigured build is reported instead of crashing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Why ``AppConfiguration`` could not be resolved.
///
/// Every case describes a build mistake (an xcconfig or Info.plist problem), never a user mistake,
/// so the associated values are safe to log publicly.
public enum ConfigurationError: Error, Equatable, Sendable {
    /// The key is absent from the configuration source, or its value is empty.
    case missingValue(ConfigurationKey)
    /// The environment value is not an ``AppEnvironment`` raw value.
    case unknownEnvironment(String)
    /// The base URL is not an absolute `http` or `https` URL with a host.
    case malformedBaseURL(String)
    /// The base URL carries user info, a query or a fragment, none of which belong in a base URL.
    case baseURLHasExtraComponents(String)
    /// The base URL uses clear-text HTTP where the environment requires HTTPS.
    case insecureBaseURL(environment: AppEnvironment, host: String)
}

extension ConfigurationError: CustomStringConvertible {
    /// A developer-facing sentence naming the offending key or value. Not localized: it is logged, never shown.
    public var description: String {
        switch self {
        case .missingValue(let key):
            "Info.plist key \(key.rawValue) is missing or empty"
        case .unknownEnvironment(let value):
            "Unknown environment \"\(value)\""
        case .malformedBaseURL(let value):
            "Base URL \"\(value)\" is not an absolute http(s) URL with a host"
        case .baseURLHasExtraComponents(let value):
            "Base URL \"\(value)\" must not carry user info, a query or a fragment"
        case .insecureBaseURL(let environment, let host):
            "Environment \(environment.rawValue) requires HTTPS for host \(host)"
        }
    }
}
