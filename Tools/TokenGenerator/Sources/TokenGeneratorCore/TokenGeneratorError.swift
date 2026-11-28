// ABOUTME: Every way turning the vendored tokens into Swift sources can fail, one case per cause.
// ABOUTME: Each case carries the offending name or value so the message says what to fix in the input.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A failure of the token generator. Nothing here can hold a secret: the input is a public file.
public enum TokenGeneratorError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The token file is not the JSON shape the generator reads. Carries the decoder's reason.
    case malformedInput(String)
    /// A colour's `hex` is not `#rrggbb`.
    case invalidHex(String)
    /// A colour's `alpha` is outside 0...1, or finer than the thousandths the asset catalog is written in.
    case invalidAlpha(Double)
    /// The token file declares a colour group this generator has no section for.
    case unknownColorGroup(String)
    /// A token name cannot be an asset name and a Swift identifier.
    case invalidTokenName(String)
    /// Two tokens of one namespace share a name, compared without case: their assets would collide on disk.
    case duplicateTokenName(String)
    /// The token file holds no colour, so the catalog would be empty.
    case noColors
    /// A scale (spacing, radius, font weight) is empty.
    case emptyScale(String)
    /// A font weight has no SwiftUI counterpart.
    case unsupportedFontWeight(name: String, value: Int)
    /// The lockfile is not the JSON shape the generator reads.
    case malformedLock(String)
    /// The vendored token file does not hash to the digest the lockfile records.
    case digestMismatch(expected: String, actual: String)
    /// The lockfile's revision is not a full 40-character commit hash.
    case invalidRevision(String)
    /// The lockfile records a SHA-256 that is not 64 lowercase hexadecimal digits.
    case invalidDigest(String)
    /// The lockfile names a repository or a path other than the one the tokens are exported from.
    case foreignSource(field: String, value: String)
    /// An output file could not be encoded. Carries the encoder's reason.
    case encoding(String)
    /// A file could not be read or written. Carries the path and the system's reason.
    case fileSystem(path: String, reason: String)
    /// The command line is not one the tool understands.
    case usage(String)

    /// A one-line explanation for the terminal.
    public var description: String {
        switch self {
        case .malformedInput(let reason): "the token file is not readable as tokens: \(reason)"
        case .invalidHex(let value): "'\(value)' is not a #rrggbb colour"
        case .invalidAlpha(let value): "alpha \(value) is not a value in 0...1 with at most three decimals"
        case .unknownColorGroup(let name): "colour group '\(name)' has no section in the generator"
        case .invalidTokenName(let name): "'\(name)' cannot name an asset and a Swift member"
        case .duplicateTokenName(let name): "token name '\(name)' is declared twice (names are compared without case)"
        case .noColors: "the token file holds no colour"
        case .emptyScale(let name): "the '\(name)' scale is empty"
        case .unsupportedFontWeight(let name, let value): "font weight '\(name)' = \(value) has no SwiftUI weight"
        case .malformedLock(let reason): "the lockfile is not readable: \(reason)"
        case .digestMismatch(let expected, let actual):
            "the vendored token file hashes to \(actual), but the lockfile records \(expected)"
        case .invalidRevision(let value): "'\(value)' is not a full 40-character commit hash"
        case .invalidDigest(let value): "'\(value)' is not a SHA-256 in lowercase hexadecimal"
        case .foreignSource(let field, let value):
            "the lockfile's \(field) is '\(value)', which is not where the tokens are exported from"
        case .encoding(let reason): "an output file could not be encoded: \(reason)"
        case .fileSystem(let path, let reason): "\(path): \(reason)"
        case .usage(let message): message
        }
    }
}
