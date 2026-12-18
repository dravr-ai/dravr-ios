// ABOUTME: Where a person reaches Dravr for help: the support address, a new email to it, and the help centre.
// ABOUTME: One home for both, so the standing screens and Settings never carry an address of their own.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Dravr's support address and help centre, the same for every build and every server.
///
/// They are constants rather than configuration values: no build talks to another support desk,
/// and a value nobody sets differently would only add a key that can go missing at launch.
///
/// ```swift
/// if let mail = SupportContact.mail(subject: subject) {
///     openURL(mail)
/// }
/// ```
public enum SupportContact {
    /// The address Dravr support answers, as the website and the agents give it.
    public static let address = "support@dravr.ai"

    /// The help centre's address without its scheme, as VoiceOver reads it after the row's title.
    /// It is the web app's `HELP_URL`, the docs hub where the athlete guides live.
    public static let helpCenterAddress = "dravr.ai/docs"

    /// The help centre, over HTTPS.
    public static var helpCenter: URL? {
        URL(string: "https://\(helpCenterAddress)")
    }

    /// The `mailto` scheme.
    private static let mailScheme = "mailto"
    /// The header a `mailto` URL fills the subject line from (RFC 6068).
    private static let subjectField = "subject"

    /// A new email to Dravr support with `subject` filled in, or `nil` if it cannot be written as
    /// a URL. The subject says what the email is about and nothing about the person: whatever
    /// else support learns, the person writes themselves.
    ///
    /// - Parameter subject: The subject line, in the person's language.
    /// - Returns: A `mailto:` URL whose subject is percent-encoded, `+` included, which some mail
    ///   apps would otherwise read as a space.
    public static func mail(subject: String) -> URL? {
        var components = URLComponents()
        components.scheme = mailScheme
        components.path = address
        components.queryItems = [URLQueryItem(name: subjectField, value: subject)]
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}
