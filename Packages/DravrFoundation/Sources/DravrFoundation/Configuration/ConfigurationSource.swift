// ABOUTME: Boundary protocol over the place build configuration is read from, with the Bundle implementation.
// ABOUTME: Lets configuration resolution run against a bundle's Info.plist in the app and plain values in tests.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// A read-only source of build configuration values.
///
/// The live implementation is `Bundle`, which reads the target's Info.plist. The keys are listed in
/// ``ConfigurationKey``.
public protocol ConfigurationSource {
    /// Returns the string stored under `key`, or `nil` when the key is absent or is not a string.
    func string(forKey key: ConfigurationKey) -> String?
}

/// The Info.plist keys a Dravr target carries, filled from the xcconfig files.
public enum ConfigurationKey: String, Sendable {
    /// The ``AppEnvironment`` raw value (`DRAVR_ENVIRONMENT` in xcconfig).
    case environment = "DravrEnvironment"
    /// The absolute base URL of the Dravr API (`DRAVR_API_BASE_URL` in xcconfig).
    case apiBaseURL = "DravrAPIBaseURL"
    /// The `aps-environment` the build is signed for, `development` or `production`
    /// (`DRAVR_APS_ENVIRONMENT` in xcconfig). The app's own key: ``APNsEnvironment`` reads it.
    case apnsEnvironment = "DravrAPNsEnvironment"
    /// The bundle's identifier (`PRODUCT_BUNDLE_IDENTIFIER`): the app names it with its push
    /// device, and the server pushes only to the topic it expects.
    case bundleIdentifier = "CFBundleIdentifier"
}

extension Bundle: ConfigurationSource {
    /// Reads `key` from the bundle's Info.plist.
    public func string(forKey key: ConfigurationKey) -> String? {
        object(forInfoDictionaryKey: key.rawValue) as? String
    }
}
