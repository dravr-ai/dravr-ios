// ABOUTME: Reads the live suite's environment: the server to test against and the account to sign in with.
// ABOUTME: A missing or invalid value fails the test that asked for it; nothing here skips or defaults.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrFoundation
import Foundation

/// Why the live suite cannot run as configured.
enum LiveEnvironmentError: Error, CustomStringConvertible {
    case missing(String)

    var description: String {
        switch self {
        case .missing(let name):
            "\(name) is not set. The live suite needs DRAVR_LIVE_BASE_URL, DRAVR_LIVE_EMAIL and DRAVR_LIVE_PASSWORD."
        }
    }
}

/// The server and the account the live suite runs against.
///
/// This target is compiled only when `DRAVR_LIVE_BASE_URL` is set (see `Package.swift`), so by
/// the time a test asks for the environment the base URL is expected. Every value is still read
/// here and required: a suite that was asked to run against a server and cannot must fail.
struct LiveEnvironment {
    static let baseURLVariable = "DRAVR_LIVE_BASE_URL"
    static let emailVariable = "DRAVR_LIVE_EMAIL"
    static let passwordVariable = "DRAVR_LIVE_PASSWORD"

    let configuration: AppConfiguration
    let email: String
    let password: String

    /// A source that names the server under test. A loopback HTTP address is the `local`
    /// environment, as a Debug build of the app is; anything else must be HTTPS.
    private struct Source: ConfigurationSource {
        let baseURL: String

        func string(forKey key: ConfigurationKey) -> String? {
            switch key {
            case .environment: baseURL.lowercased().hasPrefix("http://") ? "local" : "deployed"
            case .apiBaseURL: baseURL
            // The server's configuration only: the push identity is the app's.
            case .apnsEnvironment, .bundleIdentifier: nil
            }
        }
    }

    static func load() throws -> Self {
        let environment = ProcessInfo.processInfo.environment
        func required(_ name: String) throws -> String {
            guard let value = environment[name], !value.isEmpty else {
                throw LiveEnvironmentError.missing(name)
            }
            return value
        }
        return Self(
            configuration: try AppConfiguration(source: Source(baseURL: try required(baseURLVariable))),
            email: try required(emailVariable),
            password: try required(passwordVariable)
        )
    }

    var locale: ClientLocale {
        ClientLocale(preferredLanguages: ["en"], appLanguage: "en")
    }

    /// A client on the live transport, exactly as the app builds it.
    var client: APIClient {
        APIClient(configuration: configuration, locale: locale, transport: URLSessionTransport())
    }

    /// A session on the live client that keeps its tokens in `store`, with the live App Attest.
    func session(store: KeychainStore) -> SessionManager {
        SessionManager(
            client: client, store: store,
            evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
    }
}
