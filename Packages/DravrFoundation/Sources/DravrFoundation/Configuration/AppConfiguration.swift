// ABOUTME: Resolves which server a build talks to from the values the xcconfig files put in Info.plist.
// ABOUTME: Validates the environment and base URL once, so every later layer receives a known-good value.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The validated build configuration of a Dravr target.
///
/// Resolve it once at launch and pass it down through the SwiftUI environment or an initializer:
///
/// ```swift
/// let configuration = try AppConfiguration(source: Bundle.main)
/// ```
///
/// The environment and the base URL are the only source of "which server"; no Swift file holds a
/// server URL.
public struct AppConfiguration: Equatable, Sendable {
    /// The environment the build targets.
    public let environment: AppEnvironment
    /// The absolute base URL of the Dravr API, without user info, query or fragment.
    public let baseURL: URL

    /// Reads and validates the configuration held by `source`.
    ///
    /// - Throws: ``ConfigurationError`` when a key is missing, the environment is unknown, the base
    ///   URL is not an absolute `http`/`https` URL, or it uses clear-text HTTP where that is not
    ///   allowed (anything but a loopback host in the `local` environment).
    public init(source: some ConfigurationSource) throws(ConfigurationError) {
        let environment = try Self.environment(in: source)
        self.environment = environment
        self.baseURL = try Self.baseURL(in: source, for: environment)
    }

    private static func value(
        for key: ConfigurationKey,
        in source: some ConfigurationSource
    ) throws(ConfigurationError) -> String {
        let trimmed = source.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            throw .missingValue(key)
        }
        return trimmed
    }

    private static func environment(
        in source: some ConfigurationSource
    ) throws(ConfigurationError) -> AppEnvironment {
        let raw = try value(for: .environment, in: source)
        guard let environment = AppEnvironment(rawValue: raw) else {
            throw .unknownEnvironment(raw)
        }
        return environment
    }

    private static func baseURL(
        in source: some ConfigurationSource,
        for environment: AppEnvironment
    ) throws(ConfigurationError) -> URL {
        let raw = try value(for: .apiBaseURL, in: source)
        guard
            let components = URLComponents(string: raw),
            let scheme = components.scheme?.lowercased(),
            let host = components.host, !host.isEmpty,
            let url = components.url
        else {
            throw .malformedBaseURL(raw)
        }
        guard components.user == nil, components.password == nil, components.query == nil,
            components.fragment == nil
        else {
            throw .baseURLHasExtraComponents(raw)
        }
        switch scheme {
        case URLScheme.https:
            return url
        case URLScheme.http:
            guard environment.allowsLoopbackHTTP, LoopbackHost.contains(host) else {
                throw .insecureBaseURL(environment: environment, host: host)
            }
            return url
        default:
            throw .malformedBaseURL(raw)
        }
    }
}

/// The URL schemes a base URL may use.
private enum URLScheme {
    static let https = "https"
    static let http = "http"
}

/// The hosts that name the device itself, the only ones clear-text HTTP may reach.
private enum LoopbackHost {
    private static let names: Set<String> = ["127.0.0.1", "localhost", "::1"]
    /// `URLComponents` reports an IPv6 literal with the brackets the URL syntax requires.
    private static let ipv6Brackets = CharacterSet(charactersIn: "[]")

    static func contains(_ host: String) -> Bool {
        names.contains(host.lowercased().trimmingCharacters(in: ipv6Brackets))
    }
}
