// ABOUTME: The ways a build's configuration can be unusable, each naming the offending key or a secret-free value.
// ABOUTME: Thrown by AppConfiguration so a misconfigured build is reported instead of crashing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Why ``AppConfiguration`` could not be resolved.
///
/// Every case describes a build mistake (an xcconfig or Info.plist problem), never a user mistake.
///
/// No case carries the configured base URL: a rejected URL is exactly the one that can hold
/// `user:password@` or a query token, so the two URL cases name the key and the defect and leave
/// the value in the xcconfig file. What the other cases carry (an environment name, a host) cannot
/// hold a credential, which is what makes ``description`` safe to log with `privacy: .public`.
public enum ConfigurationError: Error, Equatable, Sendable {
    /// The key is absent from the configuration source, or its value is empty.
    case missingValue(ConfigurationKey)
    /// The environment value is not an ``AppEnvironment`` raw value.
    case unknownEnvironment(String)
    /// The base URL is not an absolute `http` or `https` URL with a host.
    case malformedBaseURL
    /// The base URL carries user info, a query or a fragment, none of which belong in a base URL.
    case baseURLHasExtraComponents
    /// The base URL uses clear-text HTTP where the environment requires HTTPS.
    case insecureBaseURL(environment: AppEnvironment, host: String)
    /// The APNs environment is neither `development` nor `production`.
    case unknownAPNsEnvironment(String)
}

extension ConfigurationError: CustomStringConvertible {
    /// A developer-facing sentence naming the offending key or value, never the base URL itself.
    /// Not localized: it is logged, never shown.
    public var description: String {
        switch self {
        case .missingValue(let key):
            "Info.plist key \(key.rawValue) is missing or empty"
        case .unknownEnvironment(let value):
            "Unknown environment \"\(value)\""
        case .malformedBaseURL:
            "Info.plist key \(ConfigurationKey.apiBaseURL.rawValue) is not an absolute http(s) URL with a host"
        case .baseURLHasExtraComponents:
            "Info.plist key \(ConfigurationKey.apiBaseURL.rawValue) must not carry user info, a query or a fragment"
        case .insecureBaseURL(let environment, let host):
            "Environment \(environment.rawValue) requires HTTPS for host \(host)"
        case .unknownAPNsEnvironment(let value):
            "Unknown APNs environment \"\(value)\": aps-environment is development or production"
        }
    }
}
