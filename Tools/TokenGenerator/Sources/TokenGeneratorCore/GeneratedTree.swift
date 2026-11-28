// ABOUTME: The generator's whole output as an in-memory tree of relative paths and bytes, before anything touches disk.
// ABOUTME: A pure function of the token document, which is what makes two runs byte-identical and the drift check possible.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Every file the generator writes, keyed by its path relative to the output directory.
public struct GeneratedTree: Equatable, Sendable {
    /// The catalog directory, relative to the output directory.
    public static let catalogPath = "Resources/Boreal.xcassets"
    /// The Swift source, relative to the output directory.
    public static let swiftSourcePath = "Generated/BorealTokens.swift"

    private static let contentsFileName = "Contents.json"
    private static let colorSetExtension = "colorset"

    /// Relative path to file bytes.
    public let files: [String: Data]

    /// The relative paths in the order they are written and listed.
    public var paths: [String] { files.keys.sorted() }

    /// The number of colour sets in the catalog.
    public var colorSetCount: Int {
        files.keys.count { $0.hasSuffix(".\(Self.colorSetExtension)/\(Self.contentsFileName)") }
    }

    /// Renders the catalog and the Swift source for a token document.
    ///
    /// - Throws: `TokenGeneratorError` when the document cannot be rendered.
    public init(document: TokenDocument) throws(TokenGeneratorError) {
        var files: [String: Data] = [
            "\(Self.catalogPath)/\(Self.contentsFileName)": try ColorSetRenderer.catalogContents()
        ]
        for token in document.colors {
            let directory = "\(Self.catalogPath)/\(token.name.assetName).\(Self.colorSetExtension)"
            files["\(directory)/\(Self.contentsFileName)"] = try ColorSetRenderer.colorSetContents(token.color)
        }
        files[Self.swiftSourcePath] = Data(try SwiftSourceRenderer.source(for: document).utf8)
        self.files = files
    }

    /// Writes the tree under `directory`, replacing the catalog so a removed token leaves no colour set behind.
    ///
    /// - Throws: `TokenGeneratorError.fileSystem` with the path that failed.
    public func write(to directory: URL) throws(TokenGeneratorError) {
        let manager = FileManager.default
        let catalog = directory.appending(path: Self.catalogPath, directoryHint: .isDirectory)
        do {
            if manager.fileExists(atPath: catalog.path(percentEncoded: false)) {
                try manager.removeItem(at: catalog)
            }
        } catch {
            throw .fileSystem(path: catalog.path(percentEncoded: false), reason: error.localizedDescription)
        }
        for path in paths {
            let file = directory.appending(path: path, directoryHint: .notDirectory)
            do {
                try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try files[path]?.write(to: file, options: .atomic)
            } catch {
                throw .fileSystem(path: file.path(percentEncoded: false), reason: error.localizedDescription)
            }
        }
    }
}
