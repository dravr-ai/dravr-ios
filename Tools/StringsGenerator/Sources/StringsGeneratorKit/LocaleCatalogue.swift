// ABOUTME: One locale of the string catalogue as dotted keys, and the checks every locale set must pass.
// ABOUTME: The upstream files are nested JSON; the server, the clients and this tool all address a string by its dotted path.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The strings of one locale, keyed by dotted path (`companion.rooms.title`).
struct LocaleCatalogue: Equatable, Sendable {
    let locale: String
    let strings: [String: String]

    /// Flattens the nested catalogue `document`. Every leaf must be a non-blank string.
    init(locale: String, document: JSONValue, path: String) throws(GeneratorError) {
        guard case .object(let root) = document else {
            throw .malformedJSON(path: path, reason: "the top level is not an object")
        }
        var strings: [String: String] = [:]
        try Self.flatten(root, prefix: "", locale: locale, into: &strings)
        self.locale = locale
        self.strings = strings
    }

    init(locale: String, strings: [String: String]) {
        self.locale = locale
        self.strings = strings
    }

    private static func flatten(
        _ members: [String: JSONValue], prefix: String, locale: String, into strings: inout [String: String]
    ) throws(GeneratorError) {
        for (name, value) in members {
            let key = prefix.isEmpty ? name : prefix + "." + name
            switch value {
            case .object(let children):
                try flatten(children, prefix: key, locale: locale, into: &strings)
            case .string(let text):
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw .blankValue(locale: locale, key: key)
                }
                strings[key] = text
            default:
                throw .nonStringLeaf(locale: locale, key: key)
            }
        }
    }

    /// The catalogue restricted to `keys`, nested the way the upstream files are.
    func nestedDocument(keeping keys: Set<String>) -> JSONValue {
        var root: [String: JSONValue] = [:]
        for key in keys.sorted() {
            guard let text = strings[key] else { continue }
            Self.insert(text, at: key.split(separator: ".").map(String.init), into: &root)
        }
        return .object(root)
    }

    private static func insert(_ text: String, at segments: [String], into members: inout [String: JSONValue]) {
        guard let head = segments.first else { return }
        if segments.count == 1 {
            members[head] = .string(text)
            return
        }
        var children: [String: JSONValue] = [:]
        if case .object(let existing) = members[head] {
            children = existing
        }
        insert(text, at: Array(segments.dropFirst()), into: &children)
        members[head] = .object(children)
    }

    /// Fails unless every catalogue carries exactly the key set of `source`.
    ///
    /// A key missing from one locale would otherwise ship as a string in the wrong language, or as
    /// the key itself, on that locale only.
    static func requireSameKeys(source: Self, others: [Self]) throws(GeneratorError) {
        let expected = Set(source.strings.keys)
        for other in others {
            let found = Set(other.strings.keys)
            let missing = expected.subtracting(found).sorted()
            guard missing.isEmpty else {
                throw .missingKeys(locale: other.locale, keys: missing)
            }
            let unexpected = found.subtracting(expected).sorted()
            guard unexpected.isEmpty else {
                throw .unexpectedKeys(locale: other.locale, keys: unexpected)
            }
        }
    }
}
