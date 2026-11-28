// ABOUTME: Every way the strings generator refuses its input, one case per cause with the offending value.
// ABOUTME: The generator fails closed: a catalogue it cannot map exactly produces an error, never a guess.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Why a vendoring or generation run stopped.
public enum GeneratorError: Error, Equatable, Sendable {
    /// A file could not be read.
    case unreadable(path: String, reason: String)
    /// A file could not be written or removed.
    case unwritable(path: String, reason: String)
    /// A file is not the JSON the generator expects.
    case malformedJSON(path: String, reason: String)
    /// A catalogue leaf is not a string.
    case nonStringLeaf(locale: String, key: String)
    /// A catalogue value is empty or only whitespace.
    case blankValue(locale: String, key: String)
    /// A locale lacks keys the source language carries.
    case missingKeys(locale: String, keys: [String])
    /// A locale carries keys the source language lacks.
    case unexpectedKeys(locale: String, keys: [String])
    /// A value mixes `{{name}}` and `{0}` placeholders.
    case mixedPlaceholderStyles(locale: String, key: String)
    /// A placeholder carries a formatter with no format-specifier equivalent.
    case unsupportedFormatter(locale: String, key: String, formatter: String)
    /// A value carries an inline markup tag, which a String Catalog would print as text.
    case inlineTag(locale: String, key: String, tag: String)
    /// A locale's placeholders differ from the source language's.
    case placeholderMismatch(locale: String, key: String, expected: [String], found: [String])
    /// A plural family has no `other` form.
    case pluralWithoutOther(stem: String)
    /// A plural family has no `count` placeholder to select its form.
    case pluralWithoutCount(stem: String)
    /// An ordinal plural key, which a String Catalog cannot express.
    case ordinalPlural(key: String)
    /// A plural family's stem is also a plain key.
    case keyCollision(key: String)
    /// Two keys map to the same Swift accessor.
    case accessorCollision(path: String)
    /// The include list selects nothing at all.
    case emptyInclude(path: String)
    /// An include entry matches no catalogue key.
    case includeMatchesNothing(entry: String)
    /// The lockfile is missing a field or holds a malformed one.
    case malformedLock(reason: String)
    /// A vendored file's digest differs from the lockfile's.
    case lockMismatch(file: String, expected: String, actual: String)
    /// The source revision is not a full commit hash.
    case invalidCommit(String)
    /// The run would write a catalogue with no string in it.
    case emptyOutput
    /// A generated Swift file would exceed the repository's line cap.
    case generatedFileTooLong(file: String, lines: Int)
}

extension GeneratorError: CustomStringConvertible {
    /// One line a person can act on.
    public var description: String {
        switch self {
        case .unreadable(let path, let reason): "cannot read \(path): \(reason)"
        case .unwritable(let path, let reason): "cannot write \(path): \(reason)"
        case .malformedJSON(let path, let reason): "\(path) is not the expected JSON: \(reason)"
        case .nonStringLeaf(let locale, let key): "\(locale): \(key) is not a string"
        case .blankValue(let locale, let key): "\(locale): \(key) is blank"
        case .missingKeys(let locale, let keys):
            "\(locale) is missing \(keys.count) key(s): \(keys.joined(separator: ", "))"
        case .unexpectedKeys(let locale, let keys):
            "\(locale) carries \(keys.count) key(s) the source language lacks: \(keys.joined(separator: ", "))"
        case .mixedPlaceholderStyles(let locale, let key):
            "\(locale): \(key) mixes {{name}} and {0} placeholders"
        case .unsupportedFormatter(let locale, let key, let formatter):
            "\(locale): \(key) uses the formatter '\(formatter)', which has no format specifier"
        case .inlineTag(let locale, let key, let tag):
            "\(locale): \(key) carries the inline tag \(tag), which a String Catalog would print"
        case .placeholderMismatch(let locale, let key, let expected, let found):
            "\(locale): \(key) interpolates \(found) where the source language interpolates \(expected)"
        case .pluralWithoutOther(let stem): "the plural key \(stem) has no 'other' form"
        case .pluralWithoutCount(let stem): "the plural key \(stem) has no {{count}} placeholder"
        case .ordinalPlural(let key): "\(key) is an ordinal plural, which a String Catalog cannot express"
        case .keyCollision(let key): "\(key) is both a plain key and a plural stem"
        case .accessorCollision(let path): "two catalogue keys map to the Swift accessor \(path)"
        case .emptyInclude(let path): "\(path) selects no key"
        case .includeMatchesNothing(let entry): "the include entry '\(entry)' matches no catalogue key"
        case .malformedLock(let reason): "the lockfile is malformed: \(reason)"
        case .lockMismatch(let file, let expected, let actual):
            "\(file) does not match the lockfile (expected \(expected), found \(actual)); vendor it again"
        case .invalidCommit(let value): "'\(value)' is not a full commit hash"
        case .emptyOutput: "the catalogue would be empty"
        case .generatedFileTooLong(let file, let lines):
            "\(file) would be \(lines) lines, over the repository's cap"
        }
    }
}
