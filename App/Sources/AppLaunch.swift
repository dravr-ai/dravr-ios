// ABOUTME: Resolves the launch state from the build configuration and records the outcome in the unified log.
// ABOUTME: A misconfigured build becomes a state the root view can show, never a crash.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import OSLog

/// What the app can show once its build configuration has been read.
enum LaunchState: Equatable {
    /// The configuration is valid; the app talks to `AppConfiguration.baseURL`, and its push
    /// tokens are issued for the APNs environment, to the bundle identifier's topic.
    case ready(AppConfiguration, APNsEnvironment, bundleID: String)
    /// The Info.plist values are unusable; the associated error says which one and why.
    case misconfigured(ConfigurationError)
}

/// Launch-time wiring that has no state of its own.
enum AppLaunch {
    /// Reads and validates the configuration in `source`, logging the result.
    static func resolve(from source: some ConfigurationSource) -> LaunchState {
        let logger = Log.logger(.configuration)
        do throws(ConfigurationError) {
            let configuration = try AppConfiguration(source: source)
            let apns = try APNsEnvironment(source: source)
            guard let bundleID = source.string(forKey: .bundleIdentifier), !bundleID.isEmpty else {
                throw ConfigurationError.missingValue(.bundleIdentifier)
            }
            logger.info(
                """
                Configuration resolved: environment=\(configuration.environment.rawValue, privacy: .public) \
                baseURL=\(Redaction.url(configuration.baseURL), privacy: .public) \
                apns=\(apns.rawValue, privacy: .public)
                """
            )
            return .ready(configuration, apns, bundleID: bundleID)
        } catch {
            // ConfigurationError never carries the configured base URL, so its description holds
            // no credential and no user data.
            logger.fault("Configuration rejected: \(error.description, privacy: .public)")
            return .misconfigured(error)
        }
    }
}
