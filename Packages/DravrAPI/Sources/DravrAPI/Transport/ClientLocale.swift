// ABOUTME: The languages a client tells the server about: Accept-Language, and ui_locales for sign-in.
// ABOUTME: Built from the system's preferred languages and the language the app is displayed in.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The language preferences sent with requests.
///
/// The server resolves the athlete's locale itself; these values only tell it what the device
/// prefers. Build one at launch:
///
/// ```swift
/// let locale = ClientLocale(
///     preferredLanguages: Locale.preferredLanguages,
///     appLanguage: Bundle.main.preferredLocalizations.first
/// )
/// ```
public struct ClientLocale: Equatable, Sendable {
    /// The most languages an `Accept-Language` value lists; the rest add bytes and no signal.
    static let maximumLanguages = 5
    /// The step between two consecutive quality values (`fr-CA, fr;q=0.9, en;q=0.8`).
    private static let qualityStepTenths = 1
    private static let fullQualityTenths = 10

    /// The `Accept-Language` header value, or `nil` when the system reported no language.
    public let acceptLanguage: String?
    /// The language the app is displayed in, sent as `ui_locales` so the hosted sign-in page
    /// speaks the same language as the screen that opened it.
    public let uiLocale: String?

    /// Creates the preferences.
    ///
    /// - Parameters:
    ///   - preferredLanguages: BCP 47 tags in preference order, as `Locale.preferredLanguages`
    ///     returns them.
    ///   - appLanguage: the localization the app bundle resolved to, if known.
    public init(preferredLanguages: [String], appLanguage: String?) {
        let languages = preferredLanguages.filter(Self.isLanguageTag).prefix(Self.maximumLanguages)
        let weighted = languages.enumerated().map { index, language in
            let tenths = Self.fullQualityTenths - index * Self.qualityStepTenths
            return tenths == Self.fullQualityTenths ? language : "\(language);q=0.\(tenths)"
        }
        self.acceptLanguage = weighted.isEmpty ? nil : weighted.joined(separator: ", ")
        self.uiLocale = appLanguage.flatMap { Self.isLanguageTag($0) ? $0 : nil }
    }

    /// Whether `value` is made only of the characters a language tag may hold, so it can be
    /// written into a header or a query without changing the meaning of either.
    private static func isLanguageTag(_ value: String) -> Bool {
        !value.isEmpty
            && value.unicodeScalars.allSatisfy { scalar in
                scalar.isASCII
                    && (scalar.properties.isAlphabetic || scalar.properties.numericType != nil || scalar == "-")
            }
    }
}
