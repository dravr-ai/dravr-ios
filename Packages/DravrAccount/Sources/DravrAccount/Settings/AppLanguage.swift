// ABOUTME: The name of the language the app speaks, for the Settings row that opens where it is chosen.
// ABOUTME: Named in that language and capitalised as a list item, as the iPhone's own language list writes it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The language the app is shown in, by name.
///
/// The app never chooses its language: the system resolves it from the iPhone's languages, or from
/// the one picked for Dravr alone on its page in the Settings app, among the localizations the app
/// ships. The resolved language is the locale's, which is the one every string is looked up in, so
/// the name read from it is the language the screen is written in.
///
/// ```swift
/// SymbolRowLabel(languageTitle, symbol: "globe", value: AppLanguage.name(of: locale))
/// ```
public enum AppLanguage {
    /// The name of `locale`'s language, written in that language: "English", "Français",
    /// "Deutsch". `nil` for a locale that names no language the system can name.
    public static func name(of locale: Locale) -> String? {
        guard let code = locale.language.languageCode?.identifier,
            let name = locale.localizedString(forLanguageCode: code), !name.isEmpty
        else {
            return nil
        }
        // French, Spanish and Portuguese write language names in lower case inside a sentence; a
        // value standing alone in a list starts with a capital, as the Settings app shows them.
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }
}
