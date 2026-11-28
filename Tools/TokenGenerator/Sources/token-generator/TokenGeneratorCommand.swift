// ABOUTME: The token-generator command line: `generate` writes DravrDesign's generated sources, `pin` vendors a token file.
// ABOUTME: It parses arguments and reports; every decision is TokenGeneratorCore's.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import TokenGeneratorCore

@main
enum TokenGeneratorCommand {
    private static let usage = """
        usage:
          token-generator generate --tokens <dir> --output <dir>
              Reads <dir>/boreal-tokens.json, checks it against <dir>/tokens.lock.json and writes
              Resources/Boreal.xcassets and Generated/BorealTokens.swift under the output directory.
          token-generator pin --from <file> --revision <40-character commit> --tokens <dir>
              Copies a boreal-tokens.json exported by dravr-platform at that commit into <dir> and
              rewrites the lockfile.
        """

    static func main() {
        do {
            report(try run(Array(CommandLine.arguments.dropFirst())), to: .standardOutput)
        } catch {
            report("token-generator: \(error.description)", to: .standardError)
            exit(EXIT_FAILURE)
        }
    }

    /// Runs one command and returns the line to print.
    private static func run(_ arguments: [String]) throws(TokenGeneratorError) -> String {
        guard let command = arguments.first else {
            throw .usage(usage)
        }
        let options = try parseOptions(Array(arguments.dropFirst()))
        switch command {
        case "generate":
            let output = try directory("--output", in: options)
            let tree = try TokenGenerator.generate(tokensDirectory: try directory("--tokens", in: options))
            try tree.write(to: output)
            return "token-generator: wrote \(tree.colorSetCount) colour sets and "
                + "\(GeneratedTree.swiftSourcePath) under \(output.path(percentEncoded: false))"
        case "pin":
            let revision = try value("--revision", in: options)
            let tokens = try directory("--tokens", in: options)
            try TokenGenerator.pin(
                source: URL(filePath: try value("--from", in: options)), revision: revision,
                tokensDirectory: tokens)
            return "token-generator: pinned \(TokenLock.tokenFileName) at \(revision)"
        default:
            throw .usage(usage)
        }
    }

    /// `--name value` pairs as a dictionary; anything else is a usage error.
    private static func parseOptions(_ arguments: [String]) throws(TokenGeneratorError) -> [String: String] {
        var options: [String: String] = [:]
        var remaining = arguments[...]
        while let name = remaining.popFirst() {
            guard name.hasPrefix("--"), let value = remaining.popFirst() else {
                throw .usage(usage)
            }
            options[name] = value
        }
        return options
    }

    private static func value(_ name: String, in options: [String: String]) throws(TokenGeneratorError) -> String {
        guard let value = options[name], !value.isEmpty else {
            throw .usage(usage)
        }
        return value
    }

    private static func directory(_ name: String, in options: [String: String]) throws(TokenGeneratorError) -> URL {
        URL(filePath: try value(name, in: options), directoryHint: .isDirectory)
    }

    private static func report(_ line: String, to handle: FileHandle) {
        handle.write(Data((line + "\n").utf8))
    }
}
