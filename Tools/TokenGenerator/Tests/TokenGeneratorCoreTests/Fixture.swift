// ABOUTME: Test support: the fixture token file, edits of it for the refusal cases, and the repository's own token file.
// ABOUTME: Fixtures are JSON resources so no test source holds a colour literal.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing
import TokenGeneratorCore

enum Fixture {
    /// The bytes of `Fixtures/tokens.json`: nine colours over the six groups, and the three scales.
    static func tokenFile() throws -> Data {
        let url = try #require(
            Bundle.module.url(forResource: "tokens", withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    /// The fixture as a parsed document.
    static func document() throws -> TokenDocument {
        try TokenDocument.parse(try tokenFile())
    }

    /// The fixture with `edit` applied to its JSON tree, re-serialised.
    static func tokenFile(editedBy edit: (inout [String: Any]) throws -> Void) throws -> Data {
        var tree = try #require(try JSONSerialization.jsonObject(with: try tokenFile()) as? [String: Any])
        try edit(&tree)
        return try JSONSerialization.data(withJSONObject: tree, options: [.sortedKeys])
    }

    /// The fixture with the value at `path` replaced (or removed when `value` is `nil`).
    static func tokenFile(setting path: [String], to value: Any?) throws -> Data {
        try tokenFile { tree in
            tree = try replacing(in: tree, path: path[...], with: value)
        }
    }

    /// A well-formed light and dark colour object, borrowed from the fixture.
    static func colour() throws -> [String: Any] {
        let tree = try #require(try JSONSerialization.jsonObject(with: try tokenFile()) as? [String: Any])
        let colors = try #require(tree["colors"] as? [String: Any])
        let scheme = try #require(colors["scheme"] as? [String: Any])
        return try #require(scheme["primary"] as? [String: Any])
    }

    /// The repository's `design/tokens` directory, found from this file's location.
    static var repositoryTokensDirectory: URL {
        var root = URL(filePath: #filePath)
        // Tools/TokenGenerator/Tests/TokenGeneratorCoreTests/Fixture.swift is five levels below the root.
        for _ in 0..<repositoryDepth {
            root.deleteLastPathComponent()
        }
        return root.appending(path: "design/tokens", directoryHint: .isDirectory)
    }

    /// A new empty directory under the system's temporary directory.
    static func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "token-generator-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static let repositoryDepth = 5

    private static func replacing(
        in tree: [String: Any], path: ArraySlice<String>, with value: Any?
    ) throws -> [String: Any] {
        var tree = tree
        let key = try #require(path.first)
        if path.count == 1 {
            tree[key] = value
        } else {
            let child = try #require(tree[key] as? [String: Any], "no object at \(key)")
            tree[key] = try replacing(in: child, path: path.dropFirst(), with: value)
        }
        return tree
    }
}
