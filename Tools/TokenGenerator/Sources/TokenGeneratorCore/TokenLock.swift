// ABOUTME: The lockfile beside the vendored token file: where it came from, at which commit, and its SHA-256.
// ABOUTME: Generation refuses a lock that names another source, and a vendored file whose bytes no longer match it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CryptoKit
public import Foundation

/// What `design/tokens/tokens.lock.json` records about the vendored token file.
public struct TokenLock: Equatable, Sendable, Codable {
    /// The file name of the vendored token file, beside the lockfile.
    public static let tokenFileName = "boreal-tokens.json"
    /// The lockfile's own name.
    public static let lockFileName = "tokens.lock.json"
    /// The repository the token file is exported by.
    public static let sourceRepository = "https://github.com/dravr-ai/dravr-platform"
    /// The token file's path in that repository.
    public static let sourcePath = "packages/shared-constants/boreal-tokens.json"

    private static let revisionLength = 40
    private static let digestLength = 64

    /// The repository the file was taken from.
    public let repository: String
    /// The full commit hash it was taken at.
    public let revision: String
    /// The file's path in that repository.
    public let path: String
    /// The lowercase hexadecimal SHA-256 of the vendored bytes.
    public let sha256: String

    /// Records a token file taken from the platform repository at `revision`.
    ///
    /// - Throws: `TokenGeneratorError.invalidRevision` unless `revision` is a full commit hash.
    public init(revision: String, tokenFile: Data) throws(TokenGeneratorError) {
        try self.init(
            repository: Self.sourceRepository, revision: revision, path: Self.sourcePath,
            sha256: Self.digest(of: tokenFile))
    }

    /// Decodes a lockfile, holding it to the rules a lock written by `pin` meets.
    ///
    /// A lockfile is the record of where the tokens came from, so one that names another
    /// repository, another path or something that is not a commit is refused when it is read and
    /// not only when it is written.
    ///
    /// - Throws: `TokenGeneratorError.foreignSource`, `.invalidRevision` or `.invalidDigest`, and
    ///   `DecodingError` for a missing key.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            repository: try container.decode(String.self, forKey: .repository),
            revision: try container.decode(String.self, forKey: .revision),
            path: try container.decode(String.self, forKey: .path),
            sha256: try container.decode(String.self, forKey: .sha256))
    }

    /// The one place a lock comes to exist, so a written lock and a read one meet the same rules.
    private init(repository: String, revision: String, path: String, sha256: String) throws(TokenGeneratorError) {
        guard repository == Self.sourceRepository else {
            throw .foreignSource(field: CodingKeys.repository.rawValue, value: repository)
        }
        guard path == Self.sourcePath else {
            throw .foreignSource(field: CodingKeys.path.rawValue, value: path)
        }
        guard Self.isLowercaseHex(revision, count: Self.revisionLength) else {
            throw .invalidRevision(revision)
        }
        guard Self.isLowercaseHex(sha256, count: Self.digestLength) else {
            throw .invalidDigest(sha256)
        }
        self.repository = repository
        self.revision = revision
        self.path = path
        self.sha256 = sha256
    }

    private enum CodingKeys: String, CodingKey {
        case repository
        case revision
        case path
        case sha256
    }

    /// Reads a lockfile's bytes.
    ///
    /// - Throws: `TokenGeneratorError.malformedLock` for bytes that are not the lock's JSON shape,
    ///   and `.foreignSource`, `.invalidRevision` or `.invalidDigest` for a value a lock cannot hold.
    public static func parse(_ data: Data) throws(TokenGeneratorError) -> Self {
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch let error as TokenGeneratorError {
            throw error
        } catch {
            throw .malformedLock(String(describing: error))
        }
    }

    /// The lockfile's bytes: sorted keys, one trailing newline.
    ///
    /// - Throws: `TokenGeneratorError.encoding` when the record cannot be encoded.
    public func rendered() throws(TokenGeneratorError) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            return try encoder.encode(self) + Data("\n".utf8)
        } catch {
            throw .encoding(String(describing: error))
        }
    }

    /// Checks that `tokenFile` is the file this lock records.
    ///
    /// - Throws: `TokenGeneratorError.digestMismatch`.
    public func verify(_ tokenFile: Data) throws(TokenGeneratorError) {
        let actual = Self.digest(of: tokenFile)
        guard actual == sha256 else {
            throw .digestMismatch(expected: sha256, actual: actual)
        }
    }

    /// The lowercase hexadecimal SHA-256 of `data`.
    public static func digest(of data: Data) -> String {
        SHA256.hash(data: data).map { byte in
            let digits = String(byte, radix: hexRadix)
            return digits.count == 1 ? "0" + digits : digits
        }.joined()
    }

    private static let hexRadix = 16

    private static func isLowercaseHex(_ text: String, count: Int) -> Bool {
        text.count == count && text.allSatisfy { $0.isASCII && $0.isHexDigit && !$0.isUppercase }
    }
}
