// ABOUTME: The generator's two operations: vendor the app's strings from the catalogue, and generate Swift from them.
// ABOUTME: Generation is a pure function of the vendored directory, so a second run over the same input writes the same bytes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The strings generator.
///
/// A build tool, outside the app's layers: it reads `design/strings` and writes the `DravrStrings`
/// package's String Catalog, its `L10n` accessors and the samples its tests resolve. Nothing in
/// the app links it.
///
/// ```swift
/// try StringsGenerator.vendor(source: catalogueCheckout, commit: hash, design: designDirectory)
/// let summary = try StringsGenerator.generate(design: designDirectory, package: packageDirectory)
/// ```
public enum StringsGenerator {
    /// The repository the catalogue is authored in.
    public static let sourceRepository = "dravr-ai/dravr-contremaitre"
    /// The directory of that repository holding one JSON file per locale.
    public static let sourceDirectory = "strings"
    /// The catalog's source language first, then every other shipped locale.
    ///
    /// English is the development language of every catalog in this repository (AGENTS.md); the
    /// copy itself is written French first in the catalogue.
    static let locales = ["en", "fr", "es", "de", "pt"]
    static let includeFileName = "strings.include"
    static let catalogPath = "Sources/DravrStrings/Resources/Localizable.xcstrings"
    static let accessorsPath = "Sources/DravrStrings/Generated"
    static let samplesPath = "Tests/DravrStringsTests/Generated"

    /// What a generation run wrote.
    public struct Summary: Equatable, Sendable {
        /// The number of String Catalog entries.
        public let entries: Int
        /// The locales every entry carries.
        public let locales: [String]
        /// The files written, relative to the package directory, sorted.
        public let files: [String]
    }

    private static func localeFile(_ locale: String) -> String { locale + ".json" }

    /// Copies the included keys of every locale from a catalogue checkout into `design`, and
    /// writes the lockfile naming `commit` and each copy's digest.
    ///
    /// - Throws: `GeneratorError` when a file is unreadable, a locale's key set differs, or an
    ///   include entry matches nothing.
    public static func vendor(source: URL, commit: String, design: URL) throws(GeneratorError) {
        let includePath = design.appending(path: includeFileName)
        let includeData = try FileStore.read(includePath)
        guard let includeText = String(bytes: includeData, encoding: .utf8) else {
            throw .unreadable(path: includePath.path, reason: "the file is not UTF-8 text")
        }
        let include = try IncludeList(parsing: includeText, path: includePath.path)
        var digests = [includeFileName: Lockfile.digest(of: includeData)]
        var selection: Set<String> = []
        var documents: [(name: String, text: String)] = []
        for locale in locales {
            let path = source.appending(path: sourceDirectory).appending(path: localeFile(locale))
            let catalogue = try LocaleCatalogue(
                locale: locale, document: JSONValue.parse(try FileStore.read(path), path: path.path), path: path.path)
            // The source language decides the selection; every other locale must carry all of it.
            if locale == locales.first {
                selection = try include.selection(from: catalogue)
            }
            let missing = selection.subtracting(catalogue.strings.keys).sorted()
            guard missing.isEmpty else {
                throw .missingKeys(locale: locale, keys: missing)
            }
            let text = catalogue.nestedDocument(keeping: selection).rendered()
            digests[localeFile(locale)] = Lockfile.digest(of: Data(text.utf8))
            documents.append((localeFile(locale), text))
        }
        let lock = try Lockfile(repository: sourceRepository, commit: commit, digests: digests)
        for document in documents {
            try FileStore.write(document.text, to: design.appending(path: document.name))
        }
        try FileStore.write(lock.document.rendered(), to: design.appending(path: Lockfile.fileName))
    }

    /// The vendored catalogues of `design`, source language first, each checked against the lockfile.
    static func vendoredCatalogues(design: URL) throws(GeneratorError) -> [LocaleCatalogue] {
        let lockPath = design.appending(path: Lockfile.fileName)
        let lock = try Lockfile(document: JSONValue.parse(try FileStore.read(lockPath), path: lockPath.path))
        try lock.verify(try FileStore.read(design.appending(path: includeFileName)), name: includeFileName)
        var catalogues: [LocaleCatalogue] = []
        for locale in locales {
            let path = design.appending(path: localeFile(locale))
            let data = try FileStore.read(path)
            try lock.verify(data, name: localeFile(locale))
            catalogues.append(
                try LocaleCatalogue(locale: locale, document: JSONValue.parse(data, path: path.path), path: path.path))
        }
        return catalogues
    }

    /// Every file a run writes for `catalogues`, by path relative to the package directory.
    static func outputs(
        for catalogues: [LocaleCatalogue]
    ) throws(GeneratorError) -> (entries: Int, files: [String: String]) {
        guard let source = catalogues.first else {
            throw .emptyOutput
        }
        let entries = try EntryBuilder.entries(source: source, others: Array(catalogues.dropFirst()))
        guard !entries.isEmpty else {
            throw .emptyOutput
        }
        var files = [catalogPath: StringCatalogRenderer.render(entries, sourceLanguage: source.locale)]
        for file in try AccessorRenderer.accessorFiles(entries) {
            files[accessorsPath + "/" + file.name] = file.contents
        }
        for samples in try AccessorRenderer.samplesFiles(entries) {
            files[samplesPath + "/" + samples.name] = samples.contents
        }
        return (entries.count, files)
    }

    /// Generates the String Catalog, the accessors and the test samples into `package`.
    ///
    /// The two generated directories are emptied of Swift files first, so an accessor file whose
    /// namespace left the catalogue does not survive.
    ///
    /// - Throws: `GeneratorError` when a vendored file does not match the lockfile, the locales
    ///   disagree, a value has no String Catalog form, or the output would be empty.
    public static func generate(design: URL, package: URL) throws(GeneratorError) -> Summary {
        let outputs = try outputs(for: try vendoredCatalogues(design: design))
        for directory in [accessorsPath, samplesPath] {
            try FileStore.removeSwiftFiles(in: package.appending(path: directory))
        }
        for (path, contents) in outputs.files {
            try FileStore.write(contents, to: package.appending(path: path))
        }
        return Summary(entries: outputs.entries, locales: locales, files: outputs.files.keys.sorted())
    }
}

/// File access with the generator's own errors.
enum FileStore {
    static func read(_ url: URL) throws(GeneratorError) -> Data {
        do {
            return try Data(contentsOf: url)
        } catch {
            throw .unreadable(path: url.path, reason: error.localizedDescription)
        }
    }

    /// Writes `text` as UTF-8, creating the parent directories.
    static func write(_ text: String, to url: URL) throws(GeneratorError) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url, options: .atomic)
        } catch {
            throw .unwritable(path: url.path, reason: error.localizedDescription)
        }
    }

    /// Removes the `.swift` files directly inside `directory`; a missing directory is already empty.
    static func removeSwiftFiles(in directory: URL) throws(GeneratorError) {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        do {
            for name in try FileManager.default.contentsOfDirectory(atPath: directory.path)
            where name.hasSuffix(".swift") {
                try FileManager.default.removeItem(at: directory.appending(path: name))
            }
        } catch {
            throw .unwritable(path: directory.path, reason: error.localizedDescription)
        }
    }
}
