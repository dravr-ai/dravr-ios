// ABOUTME: The generator end to end: the output tree, determinism down to the byte, the lock, and what a write replaces.
// ABOUTME: Runs against the fixture and against the repository's own vendored token file.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing
import TokenGeneratorCore

@Suite("Generation")
struct GenerationTests {
    private static let revision = String(repeating: "a1b2c3d4e5", count: 4)

    private func files(under directory: URL) throws -> [String: Data] {
        let root = directory.resolvingSymlinksInPath().path(percentEncoded: false)
        let enumerator = try #require(
            FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey]))
        var files: [String: Data] = [:]
        for case let url as URL in enumerator {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                continue
            }
            let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
            let relative = path.dropFirst(root.count).drop { $0 == "/" }
            files[String(relative)] = try Data(contentsOf: url)
        }
        return files
    }

    @Test("the tree holds one colour set per token, the catalog's contents and the Swift source")
    func treeHoldsOneColourSetPerToken() throws {
        let document = try Fixture.document()
        let tree = try GeneratedTree(document: document)
        #expect(tree.colorSetCount == document.colors.count)
        #expect(tree.paths.count == document.colors.count + 2)
        #expect(tree.paths.contains("Resources/Boreal.xcassets/Contents.json"))
        #expect(tree.paths.contains("Resources/Boreal.xcassets/ghostBorderFaint.colorset/Contents.json"))
        #expect(tree.paths.contains("Generated/BorealTokens.swift"))
        #expect(tree.files.values.allSatisfy { !$0.isEmpty })
    }

    @Test("two runs over the same input render byte-identical trees")
    func renderingIsDeterministic() throws {
        let first = try GeneratedTree(document: try Fixture.document())
        let second = try GeneratedTree(document: try Fixture.document())
        #expect(first.files == second.files)
    }

    @Test("two runs over the repository's token file write byte-identical directories")
    func writingIsDeterministic() throws {
        let first = try Fixture.temporaryDirectory()
        let second = try Fixture.temporaryDirectory()
        try TokenGenerator.generate(tokensDirectory: Fixture.repositoryTokensDirectory).write(to: first)
        try TokenGenerator.generate(tokensDirectory: Fixture.repositoryTokensDirectory).write(to: second)
        let written = try files(under: first)
        #expect(written.count >= 62)
        #expect(written == (try files(under: second)))
    }

    @Test("a write replaces the catalog, so a removed token leaves no colour set behind")
    func writeReplacesTheCatalog() throws {
        let directory = try Fixture.temporaryDirectory()
        try GeneratedTree(document: try Fixture.document()).write(to: directory)
        let withoutMarkInk = try TokenDocument.parse(
            try Fixture.tokenFile(setting: ["colors", "brand"], to: [String: Any]()))
        let tree = try GeneratedTree(document: withoutMarkInk)
        try tree.write(to: directory)
        #expect(Set(try files(under: directory).keys) == Set(tree.paths))
    }

    @Test("a pinned token file generates, and records where it came from")
    func pinThenGenerate() throws {
        let directory = try Fixture.temporaryDirectory()
        let source = directory.appending(path: "export.json")
        try (try Fixture.tokenFile()).write(to: source)
        let tokens = directory.appending(path: "tokens", directoryHint: .isDirectory)
        try TokenGenerator.pin(source: source, revision: Self.revision, tokensDirectory: tokens)

        let lock = try TokenLock.parse(try Data(contentsOf: tokens.appending(path: TokenLock.lockFileName)))
        #expect(lock.revision == Self.revision)
        #expect(lock.repository == "https://github.com/dravr-ai/dravr-platform")
        #expect(lock.path == "packages/shared-constants/boreal-tokens.json")
        #expect(lock.sha256 == TokenLock.digest(of: try Fixture.tokenFile()))
        let expected = try GeneratedTree(document: try Fixture.document())
        #expect(try TokenGenerator.generate(tokensDirectory: tokens) == expected)
    }

    @Test("a vendored file edited after it was pinned is refused")
    func editedInputIsRefused() throws {
        let directory = try Fixture.temporaryDirectory()
        let source = directory.appending(path: "export.json")
        try (try Fixture.tokenFile()).write(to: source)
        try TokenGenerator.pin(source: source, revision: Self.revision, tokensDirectory: directory)
        let edited = try Fixture.tokenFile(setting: ["spacing", "md"], to: 20)
        try edited.write(to: directory.appending(path: TokenLock.tokenFileName))

        #expect(
            throws: TokenGeneratorError.digestMismatch(
                expected: TokenLock.digest(of: try Fixture.tokenFile()), actual: TokenLock.digest(of: edited))
        ) {
            try TokenGenerator.generate(tokensDirectory: directory)
        }
    }

    @Test("a token file the generator would refuse is never pinned")
    func refusedFileIsNotPinned() throws {
        let directory = try Fixture.temporaryDirectory()
        let source = directory.appending(path: "export.json")
        try (try Fixture.tokenFile(setting: ["colors"], to: [String: Any]())).write(to: source)
        let tokens = directory.appending(path: "tokens", directoryHint: .isDirectory)
        #expect(throws: TokenGeneratorError.noColors) {
            try TokenGenerator.pin(source: source, revision: Self.revision, tokensDirectory: tokens)
        }
        #expect(!FileManager.default.fileExists(atPath: tokens.path(percentEncoded: false)))
    }

    @Test("a missing tokens directory is a file system error naming the path")
    func missingDirectoryIsReported() throws {
        let missing = try Fixture.temporaryDirectory().appending(path: "absent", directoryHint: .isDirectory)
        #expect {
            try TokenGenerator.generate(tokensDirectory: missing)
        } throws: { error in
            guard case .fileSystem(let path, _) = error as? TokenGeneratorError else {
                return false
            }
            return path.hasSuffix("absent/boreal-tokens.json")
        }
    }
}

@Suite("Token lock")
struct TokenLockTests {
    private static let emptyDigest = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    @Test("the digest is the lowercase hexadecimal SHA-256")
    func digestIsSHA256() {
        #expect(TokenLock.digest(of: Data()) == Self.emptyDigest)
    }

    @Test(
        "a revision that is not a full commit hash is refused",
        arguments: ["main", "ddcad2259", String(repeating: "A", count: 40), String(repeating: "g", count: 40), ""])
    func invalidRevisionIsRefused(revision: String) {
        #expect(throws: TokenGeneratorError.invalidRevision(revision)) {
            try TokenLock(revision: revision, tokenFile: Data())
        }
    }

    @Test("a lock renders to JSON that reads back as itself, with a trailing newline")
    func lockRoundTrips() throws {
        let lock = try TokenLock(revision: String(repeating: "0f", count: 20), tokenFile: Data())
        let rendered = try lock.rendered()
        #expect(rendered.last == UInt8(ascii: "\n"))
        #expect(try TokenLock.parse(rendered) == lock)
        #expect(try lock.rendered() == rendered)
    }

    @Test("a lock that is not the expected JSON is refused")
    func malformedLockIsRefused() {
        #expect {
            try TokenLock.parse(Data("{}".utf8))
        } throws: { error in
            guard case .malformedLock = error as? TokenGeneratorError else {
                return false
            }
            return true
        }
    }

    /// A lock `pin` would write, with one field replaced.
    private static func lockFile(setting field: String, to value: String) throws -> Data {
        let lock = try TokenLock(revision: String(repeating: "0f", count: 20), tokenFile: try Fixture.tokenFile())
        var tree = try #require(try JSONSerialization.jsonObject(with: try lock.rendered()) as? [String: String])
        #expect(tree[field] != nil)
        tree[field] = value
        return try JSONSerialization.data(withJSONObject: tree, options: [.sortedKeys])
    }

    @Test(
        "a lock whose revision is not a full commit hash is refused when it is read",
        arguments: ["not-a-commit", "main", "ddcad2259", String(repeating: "A", count: 40), ""])
    func readLockWithInvalidRevisionIsRefused(revision: String) throws {
        let file = try Self.lockFile(setting: "revision", to: revision)
        #expect(throws: TokenGeneratorError.invalidRevision(revision)) {
            try TokenLock.parse(file)
        }
    }

    @Test(
        "a lock naming another repository or path is refused when it is read",
        arguments: [
            ("repository", "https://github.com/evil/repo"),
            ("repository", "https://github.com/dravr-ai/dravr-platform/"),
            ("path", "packages/shared-constants/other.json"),
        ])
    func readLockFromAnotherSourceIsRefused(field: String, value: String) throws {
        let file = try Self.lockFile(setting: field, to: value)
        #expect(throws: TokenGeneratorError.foreignSource(field: field, value: value)) {
            try TokenLock.parse(file)
        }
    }

    @Test(
        "a lock whose digest is not a SHA-256 is refused when it is read",
        arguments: ["", "abc123", String(repeating: "A", count: 64), String(repeating: "g", count: 64)])
    func readLockWithInvalidDigestIsRefused(digest: String) throws {
        let file = try Self.lockFile(setting: "sha256", to: digest)
        #expect(throws: TokenGeneratorError.invalidDigest(digest)) {
            try TokenLock.parse(file)
        }
    }

    @Test("generation refuses a tokens directory whose lock names another source, though the digest matches")
    func generationRefusesAForeignLock() throws {
        let directory = try Fixture.temporaryDirectory()
        try (try Fixture.tokenFile()).write(to: directory.appending(path: TokenLock.tokenFileName))
        let value = "https://github.com/evil/repo"
        try (try Self.lockFile(setting: "repository", to: value))
            .write(to: directory.appending(path: TokenLock.lockFileName))
        #expect(throws: TokenGeneratorError.foreignSource(field: "repository", value: value)) {
            try TokenGenerator.generate(tokensDirectory: directory)
        }
    }

    @Test("the repository's lock records the vendored token file")
    func repositoryLockMatches() throws {
        let directory = Fixture.repositoryTokensDirectory
        let lock = try TokenLock.parse(try Data(contentsOf: directory.appending(path: TokenLock.lockFileName)))
        try lock.verify(try Data(contentsOf: directory.appending(path: TokenLock.tokenFileName)))
        #expect(lock.revision.count == 40)
    }
}
