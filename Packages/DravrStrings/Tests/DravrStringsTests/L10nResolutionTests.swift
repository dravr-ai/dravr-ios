// ABOUTME: Resolves every generated accessor in every shipped locale against the compiled String Catalog.
// ABOUTME: Catches a key the catalog lacks, a format that leaks a specifier, and a plural form picked wrongly.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
import Foundation
import Testing

@Suite("Generated strings resolve in every locale")
struct L10nResolutionTests {
    static let locales = ["en", "fr", "es", "de", "pt"]
    private static let table = "Localizable"
    /// A value no catalog entry holds: a lookup that returns it found no entry.
    private static let absent = "\u{1}absent"

    static func resolve(_ resource: LocalizedStringResource, in locale: String) -> String {
        var localized = resource
        localized.locale = Locale(identifier: locale)
        return String(localized: localized)
    }

    /// The compiled strings of one locale inside the package's resource bundle.
    private static func compiledStrings(for locale: String) throws -> Bundle {
        let sample = try #require(L10nSamples.all.first)
        guard case .atURL(let url) = sample.bundle else {
            throw LookupFailure.unexpectedBundle
        }
        let package = try #require(Bundle(url: url))
        let path = try #require(package.path(forResource: locale, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }

    private enum LookupFailure: Error {
        case unexpectedBundle
    }

    @Test("the bundle carries exactly the five shipped locales")
    func bundleLocalizations() throws {
        let sample = try #require(L10nSamples.all.first)
        guard case .atURL(let url) = sample.bundle else {
            throw LookupFailure.unexpectedBundle
        }
        let package = try #require(Bundle(url: url))
        #expect(Set(package.localizations) == Set(Self.locales))
    }

    @Test("every accessor has an entry and resolves to finished text", arguments: locales)
    func everyAccessorResolves(locale: String) throws {
        let compiled = try Self.compiledStrings(for: locale)
        #expect(L10nSamples.all.count > 100)
        for resource in L10nSamples.all {
            let entry = compiled.localizedString(forKey: resource.key, value: Self.absent, table: Self.table)
            #expect(entry != Self.absent, "\(locale) has no entry for \(resource.key)")
            let text = Self.resolve(resource, in: locale)
            #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(locale) \(resource.key)")
            #expect(text != resource.key, "\(locale) prints the key \(resource.key)")
            #expect(!text.contains("{{"), "\(locale) \(resource.key) leaks a catalogue slot: \(text)")
            #expect(
                text.firstMatch(of: /%[0-9]*\$?(@|lld)/) == nil,
                "\(locale) \(resource.key) leaks a format specifier: \(text)")
        }
    }

    @Test("every sample argument reaches the text", arguments: locales)
    func argumentsAreInterpolated(locale: String) {
        let text = Self.resolve(L10n.Companion.Rooms.previewOther(name: "Dravr", preview: "Bonjour"), in: locale)
        #expect(text.contains("Dravr") && text.contains("Bonjour"))
        let reconnect = Self.resolve(L10n.Companion.Sources.reconnect(provider: "Garmin"), in: locale)
        #expect(reconnect.contains("Garmin"))
    }

    @Test(
        "a title reads in its own language",
        arguments: [("en", "Threads"), ("fr", "Fils"), ("es", "Hilos"), ("de", "Verläufe"), ("pt", "Conversas")])
    func titlePerLocale(locale: String, expected: String) {
        #expect(Self.resolve(L10n.Companion.Rooms.title, in: locale) == expected)
    }

    @Test("a slot lands where each language puts it")
    func slotPosition() {
        let reconnect = L10n.Companion.Sources.reconnect(provider: "Garmin")
        #expect(Self.resolve(reconnect, in: "fr") == "Reconnecter Garmin")
        #expect(Self.resolve(reconnect, in: "de") == "Garmin erneut verbinden")
        #expect(
            Self.resolve(L10n.Companion.Rooms.previewOther(name: "Dravr", preview: "Bonjour"), in: "fr")
                == "Dravr : Bonjour")
    }

    @Test(
        "a count picks its plural form, and zero is singular in French and Portuguese",
        arguments: [
            ("en", 0, "0 sessions"), ("en", 1, "1 session"), ("en", 2, "2 sessions"),
            ("de", 0, "0 Einheiten"), ("de", 1, "1 Einheit"), ("de", 2, "2 Einheiten"),
            ("es", 0, "0 sesiones"), ("es", 1, "1 sesión"), ("es", 2, "2 sesiones"),
            ("fr", 0, "0 séance"), ("fr", 1, "1 séance"), ("fr", 2, "2 séances"),
            ("pt", 0, "0 treino"), ("pt", 1, "1 treino"), ("pt", 2, "2 treinos"),
            // CLDR gives European Portuguese `other` for zero; the catalogue's rule is the singular.
            ("pt-PT", 0, "0 treino"), ("pt-PT", 2, "2 treinos"),
            ("pt-BR", 0, "0 treino"), ("fr-CA", 0, "0 séance"), ("fr-CA", 2, "2 séances"),
        ])
    func pluralForm(locale: String, count: Int, expected: String) {
        #expect(Self.resolve(L10n.Companion.Today.sessions(count: count), in: locale) == expected)
    }

    @Test(
        "an unread count follows the same rule",
        arguments: [("fr", 0, "0 non lu"), ("fr", 3, "3 non lus"), ("pt", 0, "0 não lida")])
    func unreadCount(locale: String, count: Int, expected: String) {
        #expect(Self.resolve(L10n.Companion.Rooms.unread(count: count), in: locale) == expected)
    }
}

@Suite("A key the server sends resolves through its namespace's lookup")
struct L10nLookupTests {
    @Test("a step key the catalogue carries resolves to its string, in every locale")
    func knownKey() throws {
        let resource = try #require(L10n.Chat.Turn.Step.named("chat.turn.step.readPlan"))
        #expect(resource.key == L10n.Chat.Turn.Step.readPlan.key)
        for locale in L10nResolutionTests.locales {
            #expect(L10nResolutionTests.resolve(resource, in: locale) != "chat.turn.step.readPlan")
        }
    }

    @Test("a key the catalogue lacks, or one from another namespace, is nil")
    func unknownKey() {
        #expect(L10n.Chat.Turn.Step.named("chat.turn.step.notAStep") == nil)
        #expect(L10n.Chat.Turn.Step.named("companion.channels.telegram") == nil)
        #expect(
            L10n.Companion.Channels.named("companion.channels.telegram")?.key == L10n.Companion.Channels.telegram.key)
    }
}
