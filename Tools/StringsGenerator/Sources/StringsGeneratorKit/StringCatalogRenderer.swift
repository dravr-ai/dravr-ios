// ABOUTME: Renders catalogue entries as a `.xcstrings` document, the file Xcode and SwiftPM compile into each bundle.
// ABOUTME: Every entry is marked manual and translated, so Xcode never flags a generated key as stale or new.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Writes the String Catalog.
enum StringCatalogRenderer {
    private static let formatVersion = "1.0"
    private static let translatedState = "translated"
    // "manual" tells Xcode the key is not extracted from source, so a build never marks it stale.
    private static let manualExtraction = "manual"

    /// The `.xcstrings` text for `entries`, byte-stable for a given input.
    static func render(_ entries: [CatalogEntry], sourceLanguage: String) -> String {
        var strings: [String: JSONValue] = [:]
        for entry in entries {
            var localizations: [String: JSONValue] = [:]
            for (locale, localization) in entry.localizations {
                localizations[locale] = value(of: localization)
            }
            strings[entry.key] = .object([
                "comment": .string(comment(for: entry)),
                "extractionState": .string(manualExtraction),
                "localizations": .object(localizations),
            ])
        }
        let document: JSONValue = .object([
            "sourceLanguage": .string(sourceLanguage),
            "strings": .object(strings),
            "version": .string(formatVersion),
        ])
        return document.rendered()
    }

    private static func value(of localization: Localization) -> JSONValue {
        switch localization {
        case .plain(let text):
            return unit(text)
        case .plural(let forms):
            var variations: [String: JSONValue] = [:]
            for (category, text) in forms {
                variations[category.rawValue] = unit(text)
            }
            return .object(["variations": .object(["plural": .object(variations)])])
        }
    }

    private static func unit(_ text: String) -> JSONValue {
        .object(["stringUnit": .object(["state": .string(translatedState), "value": .string(text)])])
    }

    /// The translator comment: where the text is authored, and what each specifier stands for.
    private static func comment(for entry: CatalogEntry) -> String {
        var comment = "Generated from the catalogue key"
        comment += entry.sourceKeys.count == 1 ? " " : "s "
        comment += entry.sourceKeys.joined(separator: ", ") + "; edit it in dravr-contremaitre."
        for (index, argument) in entry.arguments.enumerated() {
            let specifier = "%\(index + 1)$" + (argument.kind == .integer ? "lld" : "@")
            comment += " \(specifier) is \(argument.name)."
        }
        return comment
    }
}
