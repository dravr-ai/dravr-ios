// ABOUTME: Selects the catalogue keys the app ships and pins the vendored copies in a lockfile.
// ABOUTME: The catalogue is private and this repository is public, so only the app's own strings are copied in.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CryptoKit
import Foundation

/// The keys the app ships: whole namespaces and single keys.
struct IncludeList: Equatable, Sendable {
    private static let commentMarker: Character = "#"
    private static let prefixTerminator: Character = "."

    /// Namespaces, each ending in a dot (`companion.`).
    let prefixes: [String]
    /// Single dotted keys.
    let keys: [String]

    /// Parses one entry per line; blank lines and `#` comments are skipped.
    init(parsing text: String, path: String) throws(GeneratorError) {
        var prefixes: [String] = []
        var keys: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let entry = line.trimmingCharacters(in: .whitespaces)
            guard !entry.isEmpty, entry.first != Self.commentMarker else { continue }
            if entry.last == Self.prefixTerminator {
                prefixes.append(entry)
            } else {
                keys.append(entry)
            }
        }
        guard !prefixes.isEmpty || !keys.isEmpty else {
            throw .emptyInclude(path: path)
        }
        self.prefixes = prefixes
        self.keys = keys
    }

    /// The keys of `catalogue` this list selects. An entry that selects nothing stops the run: it
    /// is a key the app expects and upstream no longer carries.
    func selection(from catalogue: LocaleCatalogue) throws(GeneratorError) -> Set<String> {
        var selected: Set<String> = []
        for prefix in prefixes {
            let matches = catalogue.strings.keys.filter { $0.hasPrefix(prefix) }
            guard !matches.isEmpty else {
                throw .includeMatchesNothing(entry: prefix)
            }
            selected.formUnion(matches)
        }
        for key in keys {
            guard catalogue.strings[key] != nil else {
                throw .includeMatchesNothing(entry: key)
            }
            selected.insert(key)
        }
        return selected
    }
}

/// What the vendored files are a copy of, and the digest of each.
struct Lockfile: Equatable, Sendable {
    static let fileName = "strings.lock.json"
    private static let commitLength = 40

    /// `owner/name` of the repository the catalogue is authored in.
    let repository: String
    /// The full hash of the commit the files were copied from.
    let commit: String
    /// SHA-256 of each vendored file, by file name.
    let digests: [String: String]

    init(repository: String, commit: String, digests: [String: String]) throws(GeneratorError) {
        guard commit.count == Self.commitLength, commit.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else {
            throw .invalidCommit(commit)
        }
        self.repository = repository
        self.commit = commit
        self.digests = digests
    }

    /// Reads a lockfile document.
    init(document: JSONValue) throws(GeneratorError) {
        guard case .object(let root) = document,
            case .object(let source) = root["source"],
            case .string(let repository) = source["repository"],
            case .string(let commit) = source["commit"],
            case .object(let files) = root["files"]
        else {
            throw .malformedLock(reason: "expected source.repository, source.commit and files")
        }
        var digests: [String: String] = [:]
        for (name, value) in files {
            guard case .string(let digest) = value else {
                throw .malformedLock(reason: "the digest of \(name) is not a string")
            }
            digests[name] = digest
        }
        try self.init(repository: repository, commit: commit, digests: digests)
    }

    var document: JSONValue {
        .object([
            "files": .object(digests.mapValues(JSONValue.string)),
            "source": .object(["commit": .string(commit), "repository": .string(repository)]),
        ])
    }

    /// Fails unless `data` is the file the lock recorded under `name`.
    func verify(_ data: Data, name: String) throws(GeneratorError) {
        guard let expected = digests[name] else {
            throw .malformedLock(reason: "no digest for \(name)")
        }
        let actual = Self.digest(of: data)
        guard actual == expected else {
            throw .lockMismatch(file: name, expected: expected, actual: actual)
        }
    }

    /// Lower-case hexadecimal SHA-256 of `data`.
    static func digest(of data: Data) -> String {
        SHA256.hash(data: data).map { byte in
            let hex = String(byte, radix: 16)
            return hex.count == 1 ? "0" + hex : hex
        }.joined()
    }
}
