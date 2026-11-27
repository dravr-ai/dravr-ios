// ABOUTME: Tests for the logging entry points: URL redaction and the logger factory's naming.
// ABOUTME: Proves credentials, queries and fragments never survive redaction.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
import OSLog
import Testing

@Suite("Redaction")
struct RedactionTests {
    @Test("keeps scheme, host, port and path")
    func keepsLocation() throws {
        let url = try #require(URL(string: "http://127.0.0.1:8081/api/health"))
        #expect(Redaction.url(url) == "http://127.0.0.1:8081/api/health")
    }

    @Test("drops the query, where OAuth codes and tokens travel")
    func dropsQuery() throws {
        let url = try #require(URL(string: "dravr://auth/callback?code=abc123&state=xyz"))
        let redacted = Redaction.url(url)
        #expect(redacted == "dravr://auth/callback")
        #expect(!redacted.contains("abc123"))
    }

    @Test("drops user info and the fragment")
    func dropsUserInfoAndFragment() throws {
        let url = try #require(URL(string: "https://athlete:hunter2@app.dravr.ai/me#access_token=secret"))
        let redacted = Redaction.url(url)
        #expect(redacted == "https://app.dravr.ai/me")
        #expect(!redacted.contains("hunter2"))
        #expect(!redacted.contains("secret"))
    }
}

@Suite("Log")
struct LogTests {
    @Test("uses the app bundle identifier as the shared subsystem")
    func subsystem() {
        #expect(Log.subsystem == "ai.dravr.app")
    }

    @Test("built-in categories have distinct, stable names")
    func categories() {
        #expect(LogCategory.app.rawValue == "app")
        #expect(LogCategory.configuration.rawValue == "configuration")
        #expect(LogCategory.app != LogCategory.configuration)
    }

    @Test("a layer can declare its own category and obtain a logger for it")
    func customCategory() {
        let category = LogCategory(rawValue: "tests")
        #expect(category == LogCategory(rawValue: "tests"))
        // Logging must not trap for any category; the line lands in the unified log.
        Log.logger(category).debug("logger factory exercised by \(#function, privacy: .public)")
    }
}
