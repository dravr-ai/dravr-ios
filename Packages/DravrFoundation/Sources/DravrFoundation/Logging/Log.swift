// ABOUTME: Factory for the OSLog loggers every Dravr target uses, under one subsystem and named categories.
// ABOUTME: Keeps logger construction in one place so Console filters and privacy rules stay uniform.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import OSLog

/// A named area of the product, shown as the category of a log line.
///
/// Each layer declares its own categories next to the code that logs:
///
/// ```swift
/// extension LogCategory {
///     static let network = LogCategory(rawValue: "network")
/// }
/// ```
public struct LogCategory: RawRepresentable, Hashable, Sendable {
    /// The category name as it appears in Console.
    public let rawValue: String

    /// Creates a category named `rawValue`.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Build configuration resolution.
    public static let configuration = Self(rawValue: "configuration")
    /// Design resources a bundle loads at launch: the bundled font faces.
    public static let design = Self(rawValue: "design")
}

/// Entry point for logging.
///
/// Interpolated values are private by default in OSLog. Mark a value `.public` only when it can
/// never hold a secret or personal data, and pass URLs through ``Redaction/url(_:)`` first.
/// Never interpolate an access token, a refresh token, a password or an API key, whatever the
/// privacy annotation.
public enum Log {
    /// The subsystem shared by the app and its extensions, so one Console filter shows them all.
    public static let subsystem = "ai.dravr.app"

    /// Returns the logger for `category` under the shared ``subsystem``.
    public static func logger(_ category: LogCategory) -> Logger {
        Logger(subsystem: subsystem, category: category.rawValue)
    }
}
