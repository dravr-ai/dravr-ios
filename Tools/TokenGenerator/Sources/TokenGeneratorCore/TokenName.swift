// ABOUTME: A token's name, validated once so it can be an asset directory name and a Swift member name.
// ABOUTME: The token file's camelCase key is kept as it is; a Swift keyword is escaped only where Swift needs it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A token name: an ASCII lower-camel-case identifier such as `surfaceContainerLow`.
///
/// The token file's key is the one name everywhere: the `.colorset` directory, the string handed to
/// the asset catalog and the Swift member, so a name on the web (`--color-surface-container-low`)
/// and a name in Swift differ only by case convention. The one exception is a size abbreviation
/// (`xs`, `sm`, `md`, `lg`, `xl`, `xxl`), which the Swift member spells out (`extraSmall`): the
/// repository's lint refuses a member under three characters, and Apple's own scales use the words.
public struct TokenName: Equatable, Hashable, Sendable, CustomStringConvertible {
    /// The name as the token file spells it, and as the asset catalog stores it.
    public let assetName: String

    /// Validates a token file key.
    ///
    /// - Throws: `TokenGeneratorError.invalidTokenName` unless the key starts with an ASCII lowercase
    ///   letter, continues with ASCII letters and digits, and is a size abbreviation or at least
    ///   three characters long.
    public init(_ key: String) throws(TokenGeneratorError) {
        guard let first = key.unicodeScalars.first, Self.isLowercaseLetter(first),
            key.unicodeScalars.allSatisfy({ Self.isLetter($0) || Self.isDigit($0) }),
            key.count >= Self.minimumMemberLength || Self.sizeWords[key] != nil
        else {
            throw .invalidTokenName(key)
        }
        assetName = key
    }

    /// The name as a Swift member: a size abbreviation spelled out, anything else in the same
    /// spelling, and in backticks when it is a keyword.
    public var swiftIdentifier: String {
        let member = Self.sizeWords[assetName] ?? assetName
        return Self.keywords.contains(member) ? "`\(member)`" : member
    }

    /// The asset name.
    public var description: String { assetName }

    /// Refuses two names that differ only by case, or that spell the same Swift member: on a
    /// case-insensitive volume their `.colorset` directories are one directory.
    ///
    /// - Throws: `TokenGeneratorError.duplicateTokenName` naming the second of the pair.
    public static func requireUnique(_ names: [Self]) throws(TokenGeneratorError) {
        var assets: Set<String> = []
        var members: Set<String> = []
        for name in names {
            let isNewAsset = assets.insert(name.assetName.lowercased()).inserted
            let isNewMember = members.insert(name.swiftIdentifier).inserted
            guard isNewAsset, isNewMember else {
                throw .duplicateTokenName(name.assetName)
            }
        }
    }

    /// The shortest member name the repository's lint accepts.
    private static let minimumMemberLength = 3

    /// The size abbreviations the design system's scales use, and the word each one stands for.
    private static let sizeWords: [String: String] = [
        "xs": "extraSmall", "sm": "small", "md": "medium", "lg": "large", "xl": "extraLarge",
        "xxl": "extraExtraLarge",
    ]

    private static func isLowercaseLetter(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar)
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        isLowercaseLetter(scalar) || ("A"..."Z").contains(scalar)
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(scalar)
    }

    /// The Swift keywords a lower-camel-case token key can spell; such a member is declared in backticks.
    private static let keywords: Set<String> = [
        "as", "break", "case", "catch", "class", "continue", "default", "defer", "do", "else", "enum",
        "extension", "fallthrough", "false", "for", "func", "guard", "if", "import", "in", "init", "inout",
        "internal", "is", "let", "nil", "operator", "private", "protocol", "public", "repeat", "rethrows",
        "return", "self", "static", "struct", "subscript", "super", "switch", "throw", "throws", "true",
        "try", "typealias", "var", "where", "while",
    ]
}
