// ABOUTME: The plural categories each shipped locale uses, and how catalogue keys group into plural families.
// ABOUTME: Folds the catalogue's two cardinal conventions (`stem_one`/`stem_other`, `stemOne`/`stemN`) into one entry per stem.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A CLDR plural category, named as a String Catalog names it.
enum PluralCategory: String, CaseIterable, Comparable, Sendable {
    case zero, one, two, few, many, other

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// The catalogue keys that are forms of one countable string.
struct PluralFamily: Equatable, Sendable {
    /// The key the forms share once their suffix is removed; the String Catalog entry's key.
    let stem: String
    /// The catalogue key of each form.
    let members: [PluralCategory: String]
}

/// Plural knowledge about the five shipped locales.
enum PluralRules {
    /// Cardinal categories CLDR defines for whole numbers in each shipped locale.
    ///
    /// French, Spanish and Portuguese add `many` (a round million); English and German have only
    /// `one` and `other`. A form whose category the locale does not have is left out of that
    /// locale's variations, because the system would never select it.
    static func cardinalCategories(for locale: String) -> Set<PluralCategory> {
        switch locale {
        case "fr", "es", "pt": [.one, .many, .other]
        default: [.one, .other]
        }
    }

    /// Locales in which the catalogue writes zero with the singular form ("0 non lu").
    ///
    /// The catalogue's own rule (`countKey` in the platform's chat-utils) is: one for 1, and for 0
    /// in French and Portuguese. CLDR agrees for `fr` and `pt` but not for `pt-PT`, where 0 takes
    /// `other`, and the system picks the rule from the person's region. An explicit `zero` form
    /// is honoured in every language, so these locales get one and read the same in every region.
    static let zeroIsSingular: Set<String> = ["fr", "pt"]

    private static let suffixSeparator: Character = "_"
    private static let ordinalMarker = "_ordinal"
    private static let pairSingularSuffix = "One"
    private static let pairPluralSuffix = "N"

    /// Splits `keys` into plain keys and plural families.
    ///
    /// - `stem_one`, `stem_other` (and `_zero`, `_two`, `_few`, `_many`): i18next's CLDR suffixes.
    /// - `stemOne` with a sibling `stemN`: the catalogue's explicit pairs.
    ///
    /// A suffixed key with no `other` sibling and an ordinal key stop the run: neither has a
    /// String Catalog form, and shipping one as a plain string would print the wrong number.
    static func group(_ keys: Set<String>) throws(GeneratorError) -> (plain: [String], families: [PluralFamily]) {
        var members: [String: [PluralCategory: String]] = [:]
        var plain: [String] = []
        for key in keys.sorted() {
            if let (stem, category) = suffixed(key) {
                guard !stem.hasSuffix(ordinalMarker) else {
                    throw .ordinalPlural(key: key)
                }
                members[stem, default: [:]][category] = key
            } else if let (stem, category) = paired(key, in: keys) {
                members[stem, default: [:]][category] = key
            } else {
                plain.append(key)
            }
        }
        var families: [PluralFamily] = []
        for stem in members.keys.sorted() {
            let forms = members[stem] ?? [:]
            guard forms[.other] != nil else {
                throw .pluralWithoutOther(stem: stem)
            }
            guard !plain.contains(stem) else {
                throw .keyCollision(key: stem)
            }
            families.append(PluralFamily(stem: stem, members: forms))
        }
        return (plain, families)
    }

    /// `stem` and the category of a key ending in `_one`, `_other` and so on.
    private static func suffixed(_ key: String) -> (String, PluralCategory)? {
        guard let separator = key.lastIndex(of: suffixSeparator),
            let category = PluralCategory(rawValue: String(key[key.index(after: separator)...])),
            separator > key.startIndex, key[key.index(before: separator)] != "."
        else { return nil }
        return (String(key[..<separator]), category)
    }

    /// `stem` and the category of one half of a `stemOne`/`stemN` pair whose other half is in `keys`.
    private static func paired(_ key: String, in keys: Set<String>) -> (String, PluralCategory)? {
        if key.hasSuffix(pairSingularSuffix) {
            let stem = String(key.dropLast(pairSingularSuffix.count))
            if isStem(stem), keys.contains(stem + pairPluralSuffix) { return (stem, .one) }
        }
        if key.hasSuffix(pairPluralSuffix) {
            let stem = String(key.dropLast(pairPluralSuffix.count))
            if isStem(stem), keys.contains(stem + pairSingularSuffix) { return (stem, .other) }
        }
        return nil
    }

    /// Whether `stem` still names a leaf, so `shell.One` is never read as a pair with an empty stem.
    private static func isStem(_ stem: String) -> Bool {
        guard let last = stem.last else { return false }
        return last != "."
    }
}
