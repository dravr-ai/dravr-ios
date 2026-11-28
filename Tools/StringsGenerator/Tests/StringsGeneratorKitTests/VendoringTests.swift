// ABOUTME: Tests vendoring: the include list, the lockfile and the refusal of a vendored file edited by hand.
// ABOUTME: Only the app's own keys may leave the private catalogue, and every copy is pinned by digest and commit.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import StringsGeneratorKit

@Suite("Vendoring and the lockfile")
struct VendoringTests {
    @Test("the include list separates namespaces from single keys and skips comments")
    func includeParsing() throws {
        let list = try IncludeList(parsing: "# note\n\ncompanion.\n  common.cancel  \n", path: "strings.include")
        #expect(list.prefixes == ["companion."])
        #expect(list.keys == ["common.cancel"])
    }

    @Test("an include list that selects nothing is refused")
    func emptyInclude() {
        #expect(throws: GeneratorError.emptyInclude(path: "strings.include")) {
            try IncludeList(parsing: "# nothing\n\n", path: "strings.include")
        }
    }

    @Test("an entry that matches no key is refused, naming it", arguments: ["gone.", "common.gone"])
    func unmatchedEntry(entry: String) throws {
        let list = try IncludeList(parsing: entry, path: "strings.include")
        #expect(throws: GeneratorError.includeMatchesNothing(entry: entry)) {
            try list.selection(from: LocaleCatalogue(locale: "en", strings: Fixture.english))
        }
    }

    @Test("a namespace prefix does not select a neighbour that merely starts the same")
    func prefixBoundary() throws {
        let list = try IncludeList(parsing: "companion.", path: "strings.include")
        let catalogue = LocaleCatalogue(locale: "en", strings: ["companion.a": "1", "companionExtra.b": "2"])
        #expect(try list.selection(from: catalogue) == ["companion.a"])
    }

    @Test("vendoring copies only the included keys and locks every file")
    func vendoring() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.vendor()
        let files = try fixture.files(under: fixture.design)
        #expect(
            Set(files.keys) == [
                "strings.include", "strings.lock.json", "en.json", "fr.json", "es.json", "de.json", "pt.json",
            ])
        let french = try #require(files["fr.json"])
        let frenchText = try #require(String(bytes: french, encoding: .utf8))
        #expect(!frenchText.contains("Never vendored"))
        #expect(frenchText.contains("[fr] Threads"))
        let lockData = try #require(files["strings.lock.json"])
        let lock = try Lockfile(document: JSONValue.parse(lockData, path: "lock"))
        #expect(lock.commit == Fixture.commit)
        #expect(lock.repository == "dravr-ai/dravr-contremaitre")
        #expect(Set(lock.digests.keys) == Set(files.keys).subtracting(["strings.lock.json"]))
        #expect(lock.digests["fr.json"] == Lockfile.digest(of: french))
    }

    @Test("a locale missing an included key stops vendoring")
    func vendoringParity() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var german = Fixture.english
        german["companion.rooms.title"] = nil
        try fixture.writeLocale("de", strings: german)
        #expect(throws: GeneratorError.missingKeys(locale: "de", keys: ["companion.rooms.title"])) {
            try fixture.vendor()
        }
    }

    @Test(
        "a revision that is not a full commit hash is refused",
        arguments: ["main", "e90e760", String(repeating: "G", count: 40)])
    func invalidCommit(commit: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        #expect(throws: GeneratorError.invalidCommit(commit)) {
            try StringsGenerator.vendor(source: fixture.source, commit: commit, design: fixture.design)
        }
    }

    @Test("a vendored file edited by hand no longer matches the lock", arguments: ["fr.json", "strings.include"])
    func handEdit(file: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.vendor()
        let url = fixture.design.appending(path: file)
        let edited = try Data(contentsOf: url) + Data("\n".utf8)
        try edited.write(to: url)
        #expect {
            try StringsGenerator.generate(design: fixture.design, package: fixture.package)
        } throws: { error in
            guard case .lockMismatch(let name, _, let actual) = error as? GeneratorError else { return false }
            return name == file && actual == Lockfile.digest(of: edited)
        }
    }

    @Test("a lockfile without its fields is refused")
    func malformedLock() {
        #expect(throws: GeneratorError.self) {
            try Lockfile(document: .object(["files": .object([:])]))
        }
    }

    @Test("the digest is SHA-256 in lower-case hexadecimal")
    func digest() {
        #expect(
            Lockfile.digest(of: Data("abc".utf8))
                == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
