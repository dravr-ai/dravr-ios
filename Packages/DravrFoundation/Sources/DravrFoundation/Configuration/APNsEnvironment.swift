// ABOUTME: The APNs environment the app's push tokens are issued in, read from the DravrAPNsEnvironment Info.plist key.
// ABOUTME: Debug builds are sandbox, Release builds production; the server sends each token to the gateway it names.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// Where the push tokens of this build are valid.
///
/// The xcconfig files set `DRAVR_APS_ENVIRONMENT` per configuration, and it fills the app's
/// `DravrAPNsEnvironment` Info.plist key: `development` for Debug, whose entitlements file says
/// the same, and `production` for Release, whose archive distribution signing re-signs with the
/// profile's `production` (the file itself stays `development`), so the value the app reports
/// with its token is the one it was signed for. The raw value is the server's spelling
/// (`RegisterDeviceRequest.environment` in dravr-platform `routes/notifications.rs`).
///
/// A build exported with a profile of the other kind (a Release build run from Xcode with a
/// development profile) reports the xcconfig's value, not the profile's; APNs then refuses the
/// token as `BadDeviceToken` and the server retires it. The TestFlight archive is a Release build
/// signed for distribution, so it reports `production` and matches (README, "Publishing to
/// TestFlight").
///
/// ```swift
/// let environment = try APNsEnvironment(source: Bundle.main)
/// ```
public enum APNsEnvironment: String, Equatable, Sendable {
    /// The development gateway: tokens of a build signed with `aps-environment = development`.
    case sandbox
    /// The production gateway: tokens of a build signed with `aps-environment = production`.
    case production

    /// The entitlement's two values, as Apple spells them.
    private enum Entitlement {
        static let development = "development"
        static let production = "production"
    }

    /// Reads the environment from `source`'s ``ConfigurationKey/apnsEnvironment``.
    ///
    /// - Throws: ``ConfigurationError/missingValue(_:)`` when the key is absent or empty,
    ///   ``ConfigurationError/unknownAPNsEnvironment(_:)`` for any value the entitlement cannot take.
    public init(source: some ConfigurationSource) throws(ConfigurationError) {
        let raw = source.string(forKey: .apnsEnvironment)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch raw {
        case "":
            throw .missingValue(.apnsEnvironment)
        case Entitlement.development:
            self = .sandbox
        case Entitlement.production:
            self = .production
        default:
            throw .unknownAPNsEnvironment(raw)
        }
    }
}
