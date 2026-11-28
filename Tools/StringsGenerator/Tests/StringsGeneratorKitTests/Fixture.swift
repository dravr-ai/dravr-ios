// ABOUTME: Builds a small design directory on disk for the generator's tests: five locales, an include list, a lock.
// ABOUTME: The tests run the real file-reading and file-writing paths against it, in a directory removed afterwards.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

@testable import StringsGeneratorKit

/// A temporary catalogue checkout, design directory and package directory.
struct Fixture {
    static let locales = ["en", "fr", "es", "de", "pt"]
    static let commit = String(repeating: "a1", count: 20)
    /// English text of a catalogue that exercises a plain key, slots, a plural family and a nested namespace.
    static let english: [String: String] = [
        "companion.rooms.title": "Threads",
        "companion.rooms.previewOther": "{{name}}: {{preview}}",
        "companion.rooms.unread_one": "{{count}} unread thread",
        "companion.rooms.unread_other": "{{count}} unread threads",
        "companion.thread.composer.send": "Send",
        "common.cancel": "Cancel",
        "admin.secret": "Never vendored",
    ]
    static let include = "# the app's strings\ncompanion.\ncommon.cancel\n"

    let root: URL
    var source: URL { root.appending(path: "catalogue") }
    var design: URL { root.appending(path: "design") }
    var package: URL { root.appending(path: "package") }

    /// Creates the checkout with every locale holding `english`, each value tagged with its locale.
    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "strings-generator-" + UUID().uuidString)
        for locale in Self.locales {
            try writeLocale(locale, strings: Self.english.mapValues { locale == "en" ? $0 : "[\(locale)] " + $0 })
        }
        try FileStore.write(Self.include, to: design.appending(path: "strings.include"))
    }

    /// Replaces one locale file of the catalogue checkout.
    func writeLocale(_ locale: String, strings: [String: String]) throws {
        let document = LocaleCatalogue(locale: locale, strings: strings).nestedDocument(keeping: Set(strings.keys))
        try FileStore.write(document.rendered(), to: source.appending(path: "strings/\(locale).json"))
    }

    func vendor() throws {
        try StringsGenerator.vendor(source: source, commit: Self.commit, design: design)
    }

    /// Every file under `directory`, by relative path.
    func files(under directory: URL) throws -> [String: Data] {
        var found: [String: Data] = [:]
        let base = directory.resolvingSymlinksInPath().path + "/"
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey])
        while let url = enumerator?.nextObject() as? URL {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let path = url.resolvingSymlinksInPath().path
            found[String(path.dropFirst(base.count))] = try Data(contentsOf: url)
        }
        return found
    }

    func remove() {
        // Best effort: a leftover temporary directory fails no test and the system clears it.
        try? FileManager.default.removeItem(at: root)
    }
}
