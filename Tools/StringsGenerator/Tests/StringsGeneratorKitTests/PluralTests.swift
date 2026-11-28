// ABOUTME: Tests how catalogue keys fold into plural families and which CLDR categories each locale receives.
// ABOUTME: Pins the catalogue's rule that zero is singular in French and Portuguese, and only there.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Testing

@testable import StringsGeneratorKit

@Suite("Plural mapping")
struct PluralTests {
    static let locales = ["en", "fr", "es", "de", "pt"]

    /// One catalogue per locale holding the same `strings`.
    private func catalogues(_ strings: [String: String]) -> (source: LocaleCatalogue, others: [LocaleCatalogue]) {
        let all = Self.locales.map { LocaleCatalogue(locale: $0, strings: strings) }
        return (all[0], Array(all.dropFirst()))
    }

    private func pluralForms(_ strings: [String: String], key: String, locale: String) throws -> [PluralCategory:
        String]
    {
        let (source, others) = catalogues(strings)
        let entries = try EntryBuilder.entries(source: source, others: others)
        let entry = try #require(entries.first { $0.key == key })
        guard case .plural(let forms) = try #require(entry.localizations[locale]) else {
            Issue.record("\(key) is not a plural entry in \(locale)")
            return [:]
        }
        return forms
    }

    private static let suffixed = ["rooms.unread_one": "{{count}} thread", "rooms.unread_other": "{{count}} threads"]

    @Test("CLDR-suffixed keys fold into one entry named by their stem")
    func suffixedFamily() throws {
        let (plain, families) = try PluralRules.group(Set(Self.suffixed.keys).union(["rooms.title"]))
        #expect(plain == ["rooms.title"])
        #expect(
            families == [
                PluralFamily(stem: "rooms.unread", members: [.one: "rooms.unread_one", .other: "rooms.unread_other"])
            ])
    }

    @Test("an explicit One/N pair folds the same way")
    func pairedFamily() throws {
        let (plain, families) = try PluralRules.group(["shell.unreadOne", "shell.unreadN", "auth.createOne"])
        // `createOne` has no `createN` sibling, so it is a sentence that happens to end in "One".
        #expect(plain == ["auth.createOne"])
        #expect(
            families == [
                PluralFamily(stem: "shell.unread", members: [.one: "shell.unreadOne", .other: "shell.unreadN"])
            ]
        )
    }

    @Test("English, German and Spanish read zero with the plural form", arguments: ["en", "de", "es"])
    func zeroIsPlural(locale: String) throws {
        let forms = try pluralForms(Self.suffixed, key: "rooms.unread", locale: locale)
        #expect(forms == [.one: "%1$lld thread", .other: "%1$lld threads"])
    }

    @Test("French and Portuguese read zero with the singular form", arguments: ["fr", "pt"])
    func zeroIsSingular(locale: String) throws {
        let forms = try pluralForms(Self.suffixed, key: "rooms.unread", locale: locale)
        #expect(forms == [.zero: "%1$lld thread", .one: "%1$lld thread", .other: "%1$lld threads"])
        #expect(PluralRules.zeroIsSingular == ["fr", "pt"])
    }

    @Test("a zero form the catalogue writes itself is kept in every locale", arguments: locales)
    func explicitZero(locale: String) throws {
        var strings = Self.suffixed
        strings["rooms.unread_zero"] = "No thread, {{count}}"
        #expect(try pluralForms(strings, key: "rooms.unread", locale: locale)[.zero] == "No thread, %1$lld")
    }

    @Test(
        "the many form reaches only the locales whose rules have it",
        arguments: [("en", false), ("de", false), ("fr", true), ("es", true), ("pt", true)])
    func manyCategory(locale: String, expected: Bool) throws {
        var strings = Self.suffixed
        strings["rooms.unread_many"] = "{{count}} of threads"
        let forms = try pluralForms(strings, key: "rooms.unread", locale: locale)
        #expect((forms[.many] != nil) == expected)
        #expect(PluralRules.cardinalCategories(for: locale).contains(.many) == expected)
    }

    @Test("a category no shipped locale uses is left out", arguments: locales)
    func unusedCategory(locale: String) throws {
        var strings = Self.suffixed
        strings["rooms.unread_few"] = "{{count}} few threads"
        #expect(try pluralForms(strings, key: "rooms.unread", locale: locale)[.few] == nil)
    }

    @Test("a plural entry takes its arguments in one order for every form")
    func argumentsOfAFamily() throws {
        let strings = [
            "rooms.open_one": "Open {{title}}, {{count}} unread",
            "rooms.open_other": "Open {{title}}, {{count}} unread",
        ]
        let (source, others) = catalogues(strings)
        let entry = try #require(try EntryBuilder.entries(source: source, others: others).first)
        #expect(entry.key == "rooms.open")
        #expect(entry.sourceKeys == ["rooms.open_one", "rooms.open_other"])
        #expect(
            entry.arguments == [Placeholder(name: "title", kind: .text), Placeholder(name: "count", kind: .integer)])
        #expect(
            entry.localizations["en"]
                == .plural([.one: "Open %1$@, %2$lld unread", .other: "Open %1$@, %2$lld unread"]))
    }

    @Test("a family without an other form is refused")
    func missingOther() {
        #expect(throws: GeneratorError.pluralWithoutOther(stem: "welcome.team")) {
            try PluralRules.group(["welcome.team_one", "welcome.team_many"])
        }
    }

    @Test("a family without a count is refused")
    func missingCount() {
        let (source, others) = catalogues(["groups.title_one": "Your group", "groups.title_other": "Your groups"])
        #expect(throws: GeneratorError.pluralWithoutCount(stem: "groups.title")) {
            try EntryBuilder.entries(source: source, others: others)
        }
    }

    @Test("an ordinal key is refused")
    func ordinal() {
        #expect(throws: GeneratorError.ordinalPlural(key: "streak.day_ordinal_one")) {
            try PluralRules.group(["streak.day_ordinal_one", "streak.day_ordinal_other"])
        }
    }

    @Test("a stem that is also a plain key is refused")
    func stemCollision() {
        #expect(throws: GeneratorError.keyCollision(key: "rooms.unread")) {
            try PluralRules.group(["rooms.unread", "rooms.unread_one", "rooms.unread_other"])
        }
    }

    @Test("a snake_case key that does not end in a category is a plain key")
    func snakeCaseKey() throws {
        let (plain, families) = try PluralRules.group(["blocker.owns_coaching_group", "humanCoach.group_role"])
        #expect(plain.count == 2)
        #expect(families.isEmpty)
    }
}
