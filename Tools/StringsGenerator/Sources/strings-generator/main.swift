// ABOUTME: Command line of the strings generator: `vendor` copies the app's strings in, `generate` writes Swift.
// ABOUTME: `vendor` reads the catalogue checkout's commit itself, so the lockfile never records a hash typed by hand.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import StringsGeneratorKit

/// Why the command line stopped before or outside the generator.
enum CommandError: Error, CustomStringConvertible {
    case usage
    case missingOption(String)
    case gitFailed(arguments: [String], output: String)
    case dirtySource(path: String)

    var description: String {
        switch self {
        case .usage:
            """
            usage: strings-generator vendor --source <catalogue checkout> --design <design/strings>
                   strings-generator generate --design <design/strings> --package <Packages/DravrStrings>
            """
        case .missingOption(let name): "missing option \(name)"
        case .gitFailed(let arguments, let output): "git \(arguments.joined(separator: " ")) failed: \(output)"
        case .dirtySource(let path): "\(path) has uncommitted changes, so no commit describes it"
        }
    }
}

/// The value following `name` in `arguments`.
func option(_ name: String, in arguments: [String]) throws(CommandError) -> URL {
    guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else {
        throw .missingOption(name)
    }
    return URL(filePath: arguments[index + 1])
}

/// Runs git in `directory` and returns what it printed, trimmed.
func git(_ arguments: [String], in directory: URL) throws(CommandError) -> String {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(filePath: "/usr/bin/env")
    process.arguments = ["git", "-C", directory.path] + arguments
    process.standardOutput = output
    process.standardError = output
    do {
        try process.run()
    } catch {
        throw .gitFailed(arguments: arguments, output: error.localizedDescription)
    }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard let printed = String(bytes: data, encoding: .utf8) else {
        throw .gitFailed(arguments: arguments, output: "the output is not UTF-8 text")
    }
    let text = printed.trimmingCharacters(in: .whitespacesAndNewlines)
    guard process.terminationStatus == 0 else {
        throw .gitFailed(arguments: arguments, output: text)
    }
    return text
}

func run(_ arguments: [String]) throws -> String {
    guard let command = arguments.first else { throw CommandError.usage }
    switch command {
    case "vendor":
        let source = try option("--source", in: arguments)
        let design = try option("--design", in: arguments)
        // The lock names a commit, so the files copied must be exactly that commit's.
        let pending = try git(["status", "--porcelain", "--", StringsGenerator.sourceDirectory], in: source)
        guard pending.isEmpty else { throw CommandError.dirtySource(path: source.path) }
        let commit = try git(["rev-parse", "HEAD"], in: source)
        try StringsGenerator.vendor(source: source, commit: commit, design: design)
        return "Vendored strings from \(StringsGenerator.sourceRepository) at \(commit)"
    case "generate":
        let summary = try StringsGenerator.generate(
            design: try option("--design", in: arguments), package: try option("--package", in: arguments))
        let locales = summary.locales.joined(separator: ",")
        return "Generated strings OK: \(summary.entries) entries, locales \(locales), \(summary.files.count) files"
    default:
        throw CommandError.usage
    }
}

do {
    let message = try run(Array(CommandLine.arguments.dropFirst()))
    FileHandle.standardOutput.write(Data((message + "\n").utf8))
} catch {
    FileHandle.standardError.write(Data("strings-generator: \(error)\n".utf8))
    exit(1)
}
