// ABOUTME: The generator's two operations over a tokens directory: generate the output tree, and pin a token file.
// ABOUTME: Both read the vendored file through its lock, so the output is always that of a recorded, verified input.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Turns `design/tokens/` into the generated sources of `Packages/DravrDesign`.
///
/// This is a development tool for the host: it is not linked by any app target. `DravrDesign` holds
/// its committed output, and `scripts/ci/check-generated-tokens.sh` proves the two agree.
public enum TokenGenerator {
    /// Reads the token file in `tokensDirectory`, checks it against its lock and renders the output.
    ///
    /// - Throws: `TokenGeneratorError` when a file is unreadable, the digest differs or a token is refused.
    public static func generate(tokensDirectory: URL) throws(TokenGeneratorError) -> GeneratedTree {
        let tokenFile = try read(tokensDirectory.appending(path: TokenLock.tokenFileName))
        let lock = try TokenLock.parse(try read(tokensDirectory.appending(path: TokenLock.lockFileName)))
        try lock.verify(tokenFile)
        return try GeneratedTree(document: try TokenDocument.parse(tokenFile))
    }

    /// Vendors `source` into `tokensDirectory` and records the platform commit it was exported at.
    ///
    /// The file is parsed first, so a file the generator would refuse is never pinned.
    ///
    /// - Throws: `TokenGeneratorError` when the file is unreadable, refused, or the revision is not a commit hash.
    public static func pin(source: URL, revision: String, tokensDirectory: URL) throws(TokenGeneratorError) {
        let tokenFile = try read(source)
        _ = try TokenDocument.parse(tokenFile)
        let lock = try TokenLock(revision: revision, tokenFile: tokenFile)
        try write(tokenFile, to: tokensDirectory.appending(path: TokenLock.tokenFileName))
        try write(try lock.rendered(), to: tokensDirectory.appending(path: TokenLock.lockFileName))
    }

    private static func read(_ file: URL) throws(TokenGeneratorError) -> Data {
        do {
            return try Data(contentsOf: file)
        } catch {
            throw .fileSystem(path: file.path(percentEncoded: false), reason: error.localizedDescription)
        }
    }

    private static func write(_ data: Data, to file: URL) throws(TokenGeneratorError) {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            throw .fileSystem(path: file.path(percentEncoded: false), reason: error.localizedDescription)
        }
    }
}
