// ABOUTME: Pure helpers that turn values into forms that are safe to write to the unified log.
// ABOUTME: Strips the parts of a URL that can carry credentials or personal data before it is logged.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Transformations applied to a value before it is logged with `privacy: .public`.
public enum Redaction {
    /// The text logged in place of a URL that cannot be decomposed.
    public static let unreadableURL = "<unreadable-url>"

    /// Returns `url` reduced to scheme, host, port and path.
    ///
    /// User info, the query and the fragment are dropped: OAuth codes, tokens and identifiers
    /// travel there. The path is kept, so do not use this for URLs whose path embeds a secret.
    public static func url(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return unreadableURL
        }
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        return components.string ?? unreadableURL
    }
}
