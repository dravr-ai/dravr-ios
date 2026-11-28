// ABOUTME: One String Catalog entry, built from the same key (or plural family) of every locale.
// ABOUTME: Fixes the argument order once, from the source language, and renders every locale's format against it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// What one locale prints for an entry.
enum Localization: Equatable, Sendable {
    case plain(String)
    case plural([PluralCategory: String])
}

/// One entry of the generated String Catalog, and one typed accessor.
struct CatalogEntry: Equatable, Sendable {
    /// The String Catalog key: the catalogue key, or the stem of a plural family.
    let key: String
    /// The catalogue keys the entry was built from, sorted.
    let sourceKeys: [String]
    /// What a caller passes, in the order every locale's specifiers refer to.
    let arguments: [Placeholder]
    /// The source-language text as the catalogue writes it, for documentation.
    let sourceText: String
    /// Each locale's format.
    let localizations: [String: Localization]
}

/// Builds the entries of a locale set.
enum EntryBuilder {
    /// Every entry, sorted by key. `source` decides the key set, the plural families and the
    /// argument order; `others` must match it exactly.
    static func entries(
        source: LocaleCatalogue, others: [LocaleCatalogue]
    ) throws(GeneratorError) -> [CatalogEntry] {
        try LocaleCatalogue.requireSameKeys(source: source, others: others)
        let (plain, families) = try PluralRules.group(Set(source.strings.keys))
        let catalogues = [source] + others
        var entries: [CatalogEntry] = []
        for key in plain {
            entries.append(try plainEntry(key, source: source, catalogues: catalogues))
        }
        for family in families {
            entries.append(try pluralEntry(family, source: source, catalogues: catalogues))
        }
        return entries.sorted { $0.key < $1.key }
    }

    private static func template(
        _ key: String, in catalogue: LocaleCatalogue
    ) throws(GeneratorError) -> (text: String, template: Template) {
        guard let text = catalogue.strings[key] else {
            throw .missingKeys(locale: catalogue.locale, keys: [key])
        }
        return (text, try Template(parsing: text, locale: catalogue.locale, key: key))
    }

    private static func plainEntry(
        _ key: String, source: LocaleCatalogue, catalogues: [LocaleCatalogue]
    ) throws(GeneratorError) -> CatalogEntry {
        let reference = try template(key, in: source)
        let arguments = reference.template.arguments
        var localizations: [String: Localization] = [:]
        for catalogue in catalogues {
            let format = try template(key, in: catalogue).template.format(
                arguments: arguments, escapingPercent: !arguments.isEmpty, locale: catalogue.locale, key: key)
            localizations[catalogue.locale] = .plain(format)
        }
        return CatalogEntry(
            key: key, sourceKeys: [key], arguments: arguments, sourceText: reference.text,
            localizations: localizations)
    }

    private static func pluralEntry(
        _ family: PluralFamily, source: LocaleCatalogue, catalogues: [LocaleCatalogue]
    ) throws(GeneratorError) -> CatalogEntry {
        guard let otherKey = family.members[.other] else {
            throw .pluralWithoutOther(stem: family.stem)
        }
        let reference = try template(otherKey, in: source)
        let arguments = reference.template.arguments
        guard arguments.contains(Placeholder(name: Template.countName, kind: .integer)) else {
            throw .pluralWithoutCount(stem: family.stem)
        }
        var localizations: [String: Localization] = [:]
        for catalogue in catalogues {
            let allowed = PluralRules.cardinalCategories(for: catalogue.locale)
            var forms: [PluralCategory: String] = [:]
            for (category, key) in family.members where allowed.contains(category) || category == .zero {
                forms[category] = try template(key, in: catalogue).template.format(
                    arguments: arguments, escapingPercent: true, locale: catalogue.locale, key: key)
            }
            if PluralRules.zeroIsSingular.contains(catalogue.locale), forms[.zero] == nil, let singular = forms[.one] {
                forms[.zero] = singular
            }
            localizations[catalogue.locale] = .plural(forms)
        }
        return CatalogEntry(
            key: family.stem, sourceKeys: family.members.values.sorted(), arguments: arguments,
            sourceText: reference.text, localizations: localizations)
    }
}
