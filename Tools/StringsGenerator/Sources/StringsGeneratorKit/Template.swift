// ABOUTME: Parses a catalogue value into literals and placeholders, and renders it as a printf-style format.
// ABOUTME: Maps the catalogue's `{{name}}` and `{0}` slots to positional specifiers whose order is fixed by the source language.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// What a placeholder is filled with, which decides its format specifier and its Swift type.
enum ArgumentKind: Equatable, Sendable {
    /// Any text: `%N$@`, a `String`.
    case text
    /// A whole number: `%N$lld`, an `Int`. A plural form is selected on it.
    case integer
}

/// One slot of a catalogue value.
struct Placeholder: Equatable, Sendable {
    /// The slot's name (`count`, `provider`), or its number for a positional `{0}`.
    let name: String
    let kind: ArgumentKind
}

/// A catalogue value split into what is printed as is and what is filled in.
struct Template: Equatable, Sendable {
    enum Segment: Equatable, Sendable {
        case literal(String)
        case placeholder(Placeholder)
    }

    /// The two interpolation styles of the catalogue. A key uses one, never both.
    enum Style: Equatable, Sendable {
        /// `{{name}}`, rendered by a client.
        case named
        /// `{0}`, rendered by the server.
        case positional
    }

    /// The name of the slot a plural form is selected on, as i18next defines it.
    static let countName = "count"
    private static let numberFormatter = "number"

    let segments: [Segment]
    let style: Style?

    /// The distinct placeholders in order of first appearance.
    var placeholders: [Placeholder] {
        var seen: [Placeholder] = []
        for case .placeholder(let placeholder) in segments where !seen.contains(placeholder) {
            seen.append(placeholder)
        }
        return seen
    }

    /// The arguments a caller passes, in the order every locale's format refers to them.
    ///
    /// Named slots keep their order of first appearance; positional slots follow their number, so
    /// `{1}` printed before `{0}` still takes the second argument.
    var arguments: [Placeholder] {
        guard style == .positional else { return placeholders }
        return placeholders.sorted { (Int($0.name) ?? 0) < (Int($1.name) ?? 0) }
    }

    /// Parses `text`. Refuses mixed styles, formatters with no specifier equivalent and inline tags.
    init(parsing text: String, locale: String, key: String) throws(GeneratorError) {
        var segments: [Segment] = []
        var literal = ""
        var styles: Set<String> = []
        var rest = Substring(text)
        func flush() {
            if !literal.isEmpty {
                segments.append(.literal(literal))
                literal = ""
            }
        }
        while let character = rest.first {
            if rest.hasPrefix("{{"), let close = rest.range(of: "}}") {
                let body = rest[rest.index(rest.startIndex, offsetBy: 2)..<close.lowerBound]
                flush()
                segments.append(.placeholder(try Self.named(body, locale: locale, key: key)))
                styles.insert("named")
                rest = rest[close.upperBound...]
            } else if let (number, remainder) = Self.positional(rest) {
                flush()
                segments.append(.placeholder(Placeholder(name: number, kind: .text)))
                styles.insert("positional")
                rest = remainder
            } else {
                literal.append(character)
                rest = rest.dropFirst()
            }
        }
        flush()
        guard styles.count <= 1 else {
            throw .mixedPlaceholderStyles(locale: locale, key: key)
        }
        for case .literal(let printed) in segments {
            if let tag = printed.firstMatch(of: /<\/?[A-Za-z][A-Za-z0-9]*>/) {
                throw .inlineTag(locale: locale, key: key, tag: String(tag.output))
            }
        }
        self.segments = segments
        self.style = styles.contains("named") ? .named : (styles.contains("positional") ? .positional : nil)
    }

    /// `name` or `name, formatter` from inside `{{ }}`.
    private static func named(_ body: Substring, locale: String, key: String) throws(GeneratorError) -> Placeholder {
        let parts = body.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let name = parts.first ?? ""
        guard parts.count > 1 else {
            return Placeholder(name: name, kind: name == countName ? .integer : .text)
        }
        // `{{limit, number}}` asks for the locale's digit grouping, which `%lld` applies. Options
        // such as fraction digits have no specifier form, so they stop the run.
        guard parts[1] == numberFormatter else {
            throw .unsupportedFormatter(locale: locale, key: key, formatter: parts[1])
        }
        return Placeholder(name: name, kind: .integer)
    }

    /// The number of a leading `{0}` and the text after it, or nil when `text` does not start with one.
    private static func positional(_ text: Substring) -> (String, Substring)? {
        guard text.first == "{" else { return nil }
        let digits = text.dropFirst().prefix { $0.isASCII && $0.isNumber }
        let after = text.dropFirst(1 + digits.count)
        guard !digits.isEmpty, after.first == "}" else { return nil }
        return (String(digits), after.dropFirst())
    }

    /// The value as a format string whose specifiers index into `arguments`.
    ///
    /// The specifiers are positional (`%2$@`) so a translation may order its slots as its grammar
    /// asks. A literal percent sign is doubled only when the entry takes arguments: a string with
    /// none is never run through a formatter, which would otherwise print both signs.
    func format(
        arguments: [Placeholder], escapingPercent: Bool, locale: String, key: String
    ) throws(GeneratorError) -> String {
        let expected = Set(arguments.map(\.name))
        let found = Set(placeholders.map(\.name))
        guard expected == found, placeholders.allSatisfy(arguments.contains) else {
            throw .placeholderMismatch(
                locale: locale, key: key, expected: arguments.map(\.name), found: placeholders.map(\.name))
        }
        var output = ""
        for segment in segments {
            switch segment {
            case .literal(let text):
                output.append(escapingPercent ? text.replacing("%", with: "%%") : text)
            case .placeholder(let placeholder):
                let position = (arguments.firstIndex(of: placeholder) ?? 0) + 1
                output.append("%\(position)$" + (placeholder.kind == .integer ? "lld" : "@"))
            }
        }
        return output
    }
}
