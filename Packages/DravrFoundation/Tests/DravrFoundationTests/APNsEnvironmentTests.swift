// ABOUTME: Tests the build's APNs environment: the entitlement's two values, and every other value refused at launch.
// ABOUTME: The value is the aps-environment the build is signed with, which the server is told with the device.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
import Testing

/// A configuration carrying one APNs environment value.
private struct Source: ConfigurationSource {
    let value: String?

    func string(forKey key: ConfigurationKey) -> String? {
        key == .apnsEnvironment ? value : nil
    }
}

@Suite("APNsEnvironment")
struct APNsEnvironmentTests {
    @Test("the entitlement's development is the sandbox gateway, production is production")
    func resolves() throws {
        #expect(try APNsEnvironment(source: Source(value: "development")) == .sandbox)
        #expect(try APNsEnvironment(source: Source(value: "production")) == .production)
        #expect(APNsEnvironment.sandbox.rawValue == "sandbox")
        #expect(APNsEnvironment.production.rawValue == "production")
    }

    @Test("a build without the value fails at launch, naming the key")
    func missing() {
        #expect(throws: ConfigurationError.missingValue(.apnsEnvironment)) {
            try APNsEnvironment(source: Source(value: nil))
        }
        #expect(throws: ConfigurationError.missingValue(.apnsEnvironment)) {
            try APNsEnvironment(source: Source(value: ""))
        }
    }

    @Test("a value the entitlement never carries is refused, the server's spelling included")
    func unknown() {
        #expect(throws: ConfigurationError.unknownAPNsEnvironment("sandbox")) {
            try APNsEnvironment(source: Source(value: "sandbox"))
        }
        #expect(throws: ConfigurationError.unknownAPNsEnvironment("$(DRAVR_APS_ENVIRONMENT)")) {
            try APNsEnvironment(source: Source(value: "$(DRAVR_APS_ENVIRONMENT)"))
        }
    }

    @Test("the app's own Info.plist key")
    func key() {
        #expect(ConfigurationKey.apnsEnvironment.rawValue == "DravrAPNsEnvironment")
        #expect(ConfigurationKey.bundleIdentifier.rawValue == "CFBundleIdentifier")
    }
}
