// ABOUTME: Tests for build configuration resolution: accepted environments, base URLs and every rejection.
// ABOUTME: Runs against plain dictionaries and against the real Bundle conformance.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
import Testing

/// A configuration source backed by a dictionary.
///
/// A test double, kept in the test target: it stands in for an Info.plist so each case can state
/// exactly the values it needs. `bundleConformanceReadsInfoDictionary` covers the real `Bundle`.
private struct DictionarySource: ConfigurationSource {
    var values: [ConfigurationKey: String]

    init(environment: String?, baseURL: String?) {
        values = [:]
        values[.environment] = environment
        values[.apiBaseURL] = baseURL
    }

    func string(forKey key: ConfigurationKey) -> String? {
        values[key]
    }
}

@Suite("AppConfiguration")
struct AppConfigurationTests {
    @Test("resolves the local development server over loopback HTTP")
    func resolvesLocal() throws {
        let source = DictionarySource(environment: "local", baseURL: "http://127.0.0.1:8081")
        let configuration = try AppConfiguration(source: source)
        #expect(configuration.environment == .local)
        #expect(configuration.baseURL.absoluteString == "http://127.0.0.1:8081")
    }

    @Test("resolves the deployed service over HTTPS")
    func resolvesDeployed() throws {
        let source = DictionarySource(environment: "deployed", baseURL: "https://app.dravr.ai")
        let configuration = try AppConfiguration(source: source)
        #expect(configuration.environment == .deployed)
        #expect(configuration.baseURL.absoluteString == "https://app.dravr.ai")
    }

    @Test("accepts an HTTPS tunnel in the local environment")
    func localAcceptsHTTPSTunnel() throws {
        let source = DictionarySource(environment: "local", baseURL: "https://example.trycloudflare.com")
        let configuration = try AppConfiguration(source: source)
        #expect(configuration.baseURL.host() == "example.trycloudflare.com")
    }

    @Test("trims surrounding whitespace from both values")
    func trimsWhitespace() throws {
        let source = DictionarySource(environment: " local\n", baseURL: "  http://localhost:8081 ")
        let configuration = try AppConfiguration(source: source)
        #expect(configuration.environment == .local)
        #expect(configuration.baseURL.absoluteString == "http://localhost:8081")
    }

    @Test(
        "accepts every loopback spelling over HTTP in the local environment",
        arguments: ["http://127.0.0.1:8081", "http://localhost:8081", "http://LOCALHOST:8081", "http://[::1]:8081"]
    )
    func loopbackSpellings(baseURL: String) throws {
        let source = DictionarySource(environment: "local", baseURL: baseURL)
        #expect(throws: Never.self) {
            try AppConfiguration(source: source)
        }
    }

    @Test("reports a missing or empty value by key")
    func missingValues() {
        #expect(throws: ConfigurationError.missingValue(.environment)) {
            try AppConfiguration(source: DictionarySource(environment: nil, baseURL: "https://app.dravr.ai"))
        }
        #expect(throws: ConfigurationError.missingValue(.environment)) {
            try AppConfiguration(source: DictionarySource(environment: "  ", baseURL: "https://app.dravr.ai"))
        }
        #expect(throws: ConfigurationError.missingValue(.apiBaseURL)) {
            try AppConfiguration(source: DictionarySource(environment: "deployed", baseURL: nil))
        }
    }

    @Test("rejects an environment that is not a known raw value")
    func unknownEnvironment() {
        #expect(throws: ConfigurationError.unknownEnvironment("staging")) {
            try AppConfiguration(source: DictionarySource(environment: "staging", baseURL: "https://app.dravr.ai"))
        }
    }

    @Test(
        "rejects a base URL that is not an absolute http(s) URL with a host",
        arguments: ["app.dravr.ai", "ftp://app.dravr.ai", "https://", "dravr://auth/callback", "/api"]
    )
    func malformedBaseURL(baseURL: String) {
        #expect(throws: ConfigurationError.malformedBaseURL(baseURL)) {
            try AppConfiguration(source: DictionarySource(environment: "deployed", baseURL: baseURL))
        }
    }

    @Test(
        "rejects a base URL carrying user info, a query or a fragment",
        arguments: [
            "https://user:secret@app.dravr.ai", "https://app.dravr.ai?token=abc", "https://app.dravr.ai#section",
        ]
    )
    func extraComponents(baseURL: String) {
        #expect(throws: ConfigurationError.baseURLHasExtraComponents(baseURL)) {
            try AppConfiguration(source: DictionarySource(environment: "deployed", baseURL: baseURL))
        }
    }

    @Test("rejects clear-text HTTP for the deployed service, loopback included")
    func deployedRequiresHTTPS() {
        #expect(throws: ConfigurationError.insecureBaseURL(environment: .deployed, host: "app.dravr.ai")) {
            try AppConfiguration(source: DictionarySource(environment: "deployed", baseURL: "http://app.dravr.ai"))
        }
        #expect(throws: ConfigurationError.insecureBaseURL(environment: .deployed, host: "127.0.0.1")) {
            try AppConfiguration(source: DictionarySource(environment: "deployed", baseURL: "http://127.0.0.1:8081"))
        }
    }

    @Test("rejects clear-text HTTP to a non-loopback host in the local environment")
    func localRejectsRemoteHTTP() {
        #expect(throws: ConfigurationError.insecureBaseURL(environment: .local, host: "192.168.1.20")) {
            try AppConfiguration(source: DictionarySource(environment: "local", baseURL: "http://192.168.1.20:8081"))
        }
    }

    @Test("describes each error with the offending key or value")
    func errorDescriptions() {
        #expect("\(ConfigurationError.missingValue(.apiBaseURL))".contains("DravrAPIBaseURL"))
        #expect("\(ConfigurationError.unknownEnvironment("staging"))".contains("staging"))
        #expect("\(ConfigurationError.malformedBaseURL("/api"))".contains("/api"))
        #expect("\(ConfigurationError.baseURLHasExtraComponents("https://a?b"))".contains("https://a?b"))
        let insecure = ConfigurationError.insecureBaseURL(environment: .deployed, host: "app.dravr.ai")
        #expect("\(insecure)".contains("deployed"))
        #expect("\(insecure)".contains("app.dravr.ai"))
    }

    @Test("the Bundle conformance reads string values and ignores absent keys")
    func bundleConformanceReadsInfoDictionary() {
        // The test bundle's Info.plist carries no Dravr key, so the live implementation must
        // report both as absent rather than inventing a value.
        for key in ConfigurationKey.allCases {
            #expect(Bundle.main.string(forKey: key) == nil)
        }
        #expect(throws: ConfigurationError.missingValue(.environment)) {
            try AppConfiguration(source: Bundle.main)
        }
    }
}
