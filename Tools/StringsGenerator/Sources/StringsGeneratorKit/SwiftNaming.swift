// ABOUTME: Turns catalogue key segments into Swift identifiers for the generated accessor tree.
// ABOUTME: The catalogue mixes camelCase, snake_case and kebab-case segments; Swift gets one spelling of each.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Identifier rules for generated Swift.
enum SwiftNaming {
    /// Words that cannot be used as a member name without backticks.
    private static let reservedWords: Set<String> = [
        "as", "break", "case", "catch", "class", "continue", "default", "defer", "do", "else", "enum",
        "extension", "fallthrough", "false", "for", "func", "guard", "if", "import", "in", "init", "internal",
        "is", "let", "nil", "operator", "private", "protocol", "public", "repeat", "return", "self", "static",
        "struct", "subscript", "super", "switch", "throw", "throws", "true", "try", "var", "where", "while",
    ]
    /// Names the accessor tree's own nesting already uses.
    private static let reservedTypeNames: Set<String> = ["Type", "Protocol", "Self"]

    /// The words of `segment`: split at `_`, `-` and anything that is not a letter or a digit.
    private static func words(_ segment: String) -> [Substring] {
        segment.split { !($0.isLetter || $0.isNumber) }
    }

    private static func capitalised(_ word: Substring) -> String {
        guard let first = word.first else { return "" }
        return first.uppercased() + word.dropFirst()
    }

    /// `rooms` becomes `Rooms`, `owns_coaching_group` becomes `OwnsCoachingGroup`.
    static func typeName(_ segment: String) -> String {
        let name = words(segment).map(capitalised).joined()
        let safe = reservedTypeNames.contains(name) ? name + "Strings" : name
        return startsWithDigit(safe) ? "Key" + safe : safe
    }

    /// `placeholderGroup` stays; `owns_coaching_group` becomes `ownsCoachingGroup`; `default` gets backticks.
    static func memberName(_ segment: String) -> String {
        let parts = words(segment)
        guard let head = parts.first else { return "" }
        let lowered = head.prefix(1).lowercased() + head.dropFirst()
        let name = lowered + parts.dropFirst().map(capitalised).joined()
        if startsWithDigit(name) { return "key" + name }
        return reservedWords.contains(name) ? "`\(name)`" : name
    }

    /// The argument label of a placeholder: its name, or `value0` for a positional `{0}`.
    static func argumentName(_ placeholder: Placeholder) -> String {
        startsWithDigit(placeholder.name) ? "value" + placeholder.name : memberName(placeholder.name)
    }

    private static func startsWithDigit(_ name: String) -> Bool {
        name.first?.isNumber ?? false
    }
}
