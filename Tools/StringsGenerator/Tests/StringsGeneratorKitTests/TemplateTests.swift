// ABOUTME: Tests the mapping from the catalogue's `{{name}}` and `{0}` slots to positional format specifiers.
// ABOUTME: Covers argument order across locales, integer slots, percent escaping and every refused shape.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Testing

@testable import StringsGeneratorKit

@Suite("Interpolation mapping")
struct TemplateTests {
    private func template(_ text: String, locale: String = "en") throws -> Template {
        try Template(parsing: text, locale: locale, key: "test.key")
    }

    private func format(_ text: String, against reference: String, locale: String = "fr") throws -> String {
        let arguments = try template(reference).arguments
        return try template(text, locale: locale).format(
            arguments: arguments, escapingPercent: !arguments.isEmpty, locale: locale, key: "test.key")
    }

    @Test("a value without a slot is printed as written")
    func plainText() throws {
        let parsed = try template("Threads")
        #expect(parsed.arguments.isEmpty)
        #expect(parsed.style == nil)
        #expect(try format("Fils", against: "Threads") == "Fils")
    }

    @Test("named slots become positional specifiers in the source language's order")
    func namedSlots() throws {
        let reference = "{{name}}: {{preview}}"
        #expect(try template(reference).arguments.map(\.name) == ["name", "preview"])
        #expect(try format(reference, against: reference, locale: "en") == "%1$@: %2$@")
    }

    @Test("a translation that reorders its slots keeps each argument's number")
    func reorderedSlots() throws {
        let english = "{{provider}} since {{date}}"
        #expect(try format("Depuis le {{date}} : {{provider}}", against: english) == "Depuis le %2$@ : %1$@")
        #expect(try format("{{provider}} seit {{date}}", against: english, locale: "de") == "%1$@ seit %2$@")
    }

    @Test("a repeated slot reuses its specifier")
    func repeatedSlot() throws {
        let english = "Open {{title}}, {{title}} again"
        #expect(try template(english).arguments.count == 1)
        #expect(try format(english, against: english, locale: "en") == "Open %1$@, %1$@ again")
    }

    @Test("count and a number formatter are whole numbers", arguments: ["{{count}} unread", "{{limit, number}} left"])
    func integerSlots(text: String) throws {
        let parsed = try template(text)
        #expect(parsed.arguments.map(\.kind) == [.integer])
        #expect(try format(text, against: text, locale: "en").hasPrefix("%1$lld"))
    }

    @Test("spaces inside the braces are not part of the name")
    func paddedSlot() throws {
        #expect(try template("Hello {{ name }}").arguments == [Placeholder(name: "name", kind: .text)])
    }

    @Test("server-rendered positional slots follow their number, not their place")
    func positionalSlots() throws {
        let english = "{1} joined {0}"
        let parsed = try template(english)
        #expect(parsed.style == .positional)
        #expect(parsed.arguments.map(\.name) == ["0", "1"])
        #expect(try format(english, against: english, locale: "en") == "%2$@ joined %1$@")
        #expect(try format("{0} accueille {1}", against: english) == "%1$@ accueille %2$@")
    }

    @Test("a brace that is not a slot stays literal")
    func literalBraces() throws {
        let parsed = try template("Use {braces} and {0x}")
        #expect(parsed.arguments.isEmpty)
        #expect(parsed.segments == [.literal("Use {braces} and {0x}")])
    }

    @Test("a percent sign is doubled only where a formatter will read the string")
    func percentEscaping() throws {
        #expect(try format("100 % fait", against: "100 % done") == "100 % fait")
        #expect(try format("{{name}} à 100 %", against: "{{name}} at 100 %") == "%1$@ à 100 %%")
    }

    @Test("a value mixing both styles is refused")
    func mixedStyles() {
        #expect(throws: GeneratorError.mixedPlaceholderStyles(locale: "en", key: "test.key")) {
            try template("{{name}} and {0}")
        }
    }

    @Test("a formatter with options is refused, naming it")
    func unsupportedFormatter() {
        let formatter = "number(minimumFractionDigits: 1)"
        #expect(throws: GeneratorError.unsupportedFormatter(locale: "en", key: "test.key", formatter: formatter)) {
            try template("{{percent, \(formatter)}} %")
        }
    }

    @Test("an inline markup tag is refused, naming it")
    func inlineTag() {
        #expect(throws: GeneratorError.inlineTag(locale: "en", key: "test.key", tag: "<portal>")) {
            try template("Open the <portal>portal</portal>")
        }
    }

    @Test("a comparison sign is not a tag")
    func lessThanSign() throws {
        #expect(try template("pace < 5 min and > 4 min").arguments.isEmpty)
    }

    @Test("a locale that drops or renames a slot is refused")
    func slotMismatch() {
        #expect(
            throws: GeneratorError.placeholderMismatch(
                locale: "fr", key: "test.key", expected: ["provider"], found: ["fournisseur"])
        ) {
            try format("Reconnecter {{fournisseur}}", against: "Reconnect {{provider}}")
        }
        #expect(
            throws: GeneratorError.placeholderMismatch(locale: "fr", key: "test.key", expected: ["provider"], found: [])
        ) {
            try format("Reconnecter", against: "Reconnect {{provider}}")
        }
    }

    @Test("a slot that changes kind between locales is refused")
    func kindMismatch() {
        #expect(throws: GeneratorError.self) {
            try format("{{limit}} restants", against: "{{limit, number}} left")
        }
    }
}
