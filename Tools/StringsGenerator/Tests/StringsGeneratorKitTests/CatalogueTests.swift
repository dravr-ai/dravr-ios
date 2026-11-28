// ABOUTME: Tests the locale catalogue: flattening, key-set parity across locales and the JSON writer's stability.
// ABOUTME: A locale that misses a key must stop the run and name both the locale and the key.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import StringsGeneratorKit

@Suite("Locale catalogues")
struct CatalogueTests {
    private func catalogue(_ json: String, locale: String = "en") throws -> LocaleCatalogue {
        let document = try JSONValue.parse(Data(json.utf8), path: "\(locale).json")
        return try LocaleCatalogue(locale: locale, document: document, path: "\(locale).json")
    }

    @Test("nested objects flatten to dotted keys")
    func flattening() throws {
        let flat = try catalogue(#"{"a": {"b": {"c": "deep"}, "d": "shallow"}, "e": {"f": "other"}}"#)
        #expect(flat.strings == ["a.b.c": "deep", "a.d": "shallow", "e.f": "other"])
    }

    @Test(
        "a leaf that is not a string is refused",
        arguments: [#"{"a": {"b": 3}}"#, #"{"a": {"b": ["x"]}}"#, #"{"a": {"b": null}}"#])
    func nonStringLeaf(json: String) {
        #expect(throws: GeneratorError.nonStringLeaf(locale: "en", key: "a.b")) {
            try catalogue(json)
        }
    }

    @Test("a blank value is refused")
    func blankValue() {
        #expect(throws: GeneratorError.blankValue(locale: "fr", key: "a.b")) {
            try catalogue(#"{"a": {"b": "  "}}"#, locale: "fr")
        }
    }

    @Test("text that is not JSON is refused, naming the file")
    func malformed() {
        #expect(throws: GeneratorError.self) {
            try catalogue("{ not json")
        }
    }

    @Test("a locale missing a key stops the run and names the locale and the key")
    func missingKey() throws {
        let english = LocaleCatalogue(locale: "en", strings: ["a.one": "1", "a.two": "2", "a.three": "3"])
        let french = LocaleCatalogue(locale: "fr", strings: ["a.one": "1"])
        let failure = GeneratorError.missingKeys(locale: "fr", keys: ["a.three", "a.two"])
        #expect(throws: failure) {
            try LocaleCatalogue.requireSameKeys(source: english, others: [english, french])
        }
        #expect(failure.description.contains("fr") && failure.description.contains("a.three, a.two"))
        #expect(throws: failure) {
            try EntryBuilder.entries(source: english, others: [french])
        }
    }

    @Test("a locale carrying a key the source language lacks stops the run")
    func unexpectedKey() {
        let english = LocaleCatalogue(locale: "en", strings: ["a.one": "1"])
        let german = LocaleCatalogue(locale: "de", strings: ["a.one": "1", "a.extra": "x"])
        #expect(throws: GeneratorError.unexpectedKeys(locale: "de", keys: ["a.extra"])) {
            try LocaleCatalogue.requireSameKeys(source: english, others: [german])
        }
    }

    @Test("identical key sets pass")
    func sameKeys() throws {
        let english = LocaleCatalogue(locale: "en", strings: ["a.one": "1"])
        try LocaleCatalogue.requireSameKeys(
            source: english, others: [LocaleCatalogue(locale: "pt", strings: ["a.one": "um"])])
    }

    @Test("the nested document keeps only the selected keys")
    func nesting() throws {
        let flat = LocaleCatalogue(locale: "en", strings: ["a.b.c": "deep", "a.d": "shallow", "e.f": "other"])
        let document = flat.nestedDocument(keeping: ["a.b.c", "a.d"])
        #expect(document == .object(["a": .object(["b": .object(["c": .string("deep")]), "d": .string("shallow")])]))
    }

    @Test("the writer sorts keys, keeps accents and escapes what JSON requires")
    func rendering() {
        let document: JSONValue = .object([
            "b": .string("« Fils » \"cité\"\n\ttab \\"),
            "a": .object(["z": .string("é"), "y": .array([.number(2), .bool(true), .null])]),
        ])
        let expected = """
            {
              "a": {
                "y": [
                  2,
                  true,
                  null
                ],
                "z": "é"
              },
              "b": "« Fils » \\"cité\\"\\n\\ttab \\\\"
            }

            """
        #expect(document.rendered() == expected)
    }

    @Test("rendering then parsing returns the same document")
    func roundTrip() throws {
        let document: JSONValue = .object([
            "k": .string("a\u{1}b \"q\" \\ é 日本"), "empty": .object([:]), "list": .array([]),
        ])
        #expect(try JSONValue.parse(Data(document.rendered().utf8), path: "memory") == document)
    }
}
