// ABOUTME: Tests a whole generation run: the String Catalog, the accessor files, determinism and the empty-output refusal.
// ABOUTME: Runs the generator against a design directory on disk, the way the drift check does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import StringsGeneratorKit

@Suite("Generation")
struct GenerationTests {
    private static let catalogPath = "Sources/DravrStrings/Resources/Localizable.xcstrings"

    private func generated() throws -> (summary: StringsGenerator.Summary, files: [String: Data]) {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.vendor()
        let summary = try StringsGenerator.generate(design: fixture.design, package: fixture.package)
        return (summary, try fixture.files(under: fixture.package))
    }

    private func text(_ files: [String: Data], _ path: String) throws -> String {
        let data = try #require(files[path], "\(path) was not written")
        return try #require(String(bytes: data, encoding: .utf8))
    }

    @Test("a run writes the catalog, one accessor file per namespace and the samples")
    func writtenFiles() throws {
        let (summary, files) = try generated()
        #expect(summary.entries == 5)
        #expect(summary.locales == Fixture.locales)
        #expect(
            Set(files.keys) == [
                Self.catalogPath,
                "Sources/DravrStrings/Generated/L10n.swift",
                "Sources/DravrStrings/Generated/L10n+Common.swift",
                "Sources/DravrStrings/Generated/L10n+Companion.swift",
                "Sources/DravrStrings/Generated/L10n+CompanionRooms.swift",
                "Sources/DravrStrings/Generated/L10n+CompanionThread.swift",
                "Sources/DravrStrings/Generated/L10n+CompanionThreadComposer.swift",
                "Tests/DravrStringsTests/Generated/L10nSamples.swift",
                "Tests/DravrStringsTests/Generated/L10nSamples+Part1.swift",
            ])
        #expect(Set(summary.files) == Set(files.keys))
    }

    @Test("the catalog names English as its source and carries every locale of every entry")
    func catalogDocument() throws {
        let (_, files) = try generated()
        let document = try JSONValue.parse(try #require(files[Self.catalogPath]), path: "catalog")
        guard case .object(let root) = document, case .object(let strings) = root["strings"] else {
            Issue.record("the catalog has no strings object")
            return
        }
        #expect(root["sourceLanguage"] == .string("en"))
        #expect(root["version"] == .string("1.0"))
        #expect(
            Set(strings.keys) == [
                "common.cancel", "companion.rooms.previewOther", "companion.rooms.title", "companion.rooms.unread",
                "companion.thread.composer.send",
            ])
        for (key, value) in strings {
            guard case .object(let entry) = value, case .object(let localizations) = entry["localizations"] else {
                Issue.record("\(key) has no localizations")
                continue
            }
            #expect(Set(localizations.keys) == Set(Fixture.locales), "\(key)")
            #expect(entry["extractionState"] == .string("manual"), "\(key)")
        }
    }

    @Test("a catalog entry carries the format, the plural forms and a translator comment")
    func catalogEntries() throws {
        let (_, files) = try generated()
        let catalog = try text(files, Self.catalogPath)
        #expect(catalog.contains(#""value": "[fr] %1$@: %2$@""#))
        #expect(catalog.contains(#""value": "%1$lld unread threads""#))
        #expect(catalog.contains("%1$@ is name. %2$@ is preview."))
        #expect(catalog.contains("companion.rooms.unread_one, companion.rooms.unread_other"))
        #expect(!catalog.contains("{{"))
        #expect(!catalog.contains("Never vendored"))
    }

    @Test("accessors are typed by their slots and never nest one enum in another")
    func accessors() throws {
        let (_, files) = try generated()
        let rooms = try text(files, "Sources/DravrStrings/Generated/L10n+CompanionRooms.swift")
        #expect(rooms.contains("extension L10n.Companion {"))
        #expect(rooms.contains("public static var title: LocalizedStringResource {"))
        #expect(rooms.contains("public static func unread(count: Int) -> LocalizedStringResource {"))
        #expect(
            rooms.contains(
                "public static func previewOther(name: String, preview: String) -> LocalizedStringResource {"))
        #expect(rooms.contains(#"L10n.text("companion.rooms.previewOther", "\(name) \(preview)")"#))
        #expect(rooms.components(separatedBy: "public enum ").count == 2)
        let samples = try text(files, "Tests/DravrStringsTests/Generated/L10nSamples+Part1.swift")
        #expect(samples.contains("L10n.Companion.Rooms.unread(count: 2),"))
        #expect(samples.contains(#"L10n.Companion.Rooms.previewOther(name: "<name>", preview: "<preview>"),"#))
        #expect(samples.contains("L10n.Companion.Thread.Composer.send,"))
        let joined = try text(files, "Tests/DravrStringsTests/Generated/L10nSamples.swift")
        #expect(joined.contains("static let all: [LocalizedStringResource] = part1\n"))
    }

    @Test("a catalogue past one file's worth of calls splits its samples, each file under the cap")
    func samplesSplit() throws {
        let entries = (0..<800).map {
            CatalogEntry(
                key: "companion.many.key\($0)", sourceKeys: [], arguments: [], sourceText: "", localizations: [:])
        }
        let files = try AccessorRenderer.samplesFiles(entries)
        #expect(
            files.map(\.name).sorted() == [
                "L10nSamples+Part1.swift", "L10nSamples+Part2.swift", "L10nSamples+Part3.swift", "L10nSamples.swift",
            ])
        for file in files {
            #expect(file.contents.split(separator: "\n").count <= AccessorRenderer.lineCap, "\(file.name)")
        }
        let joined = try #require(files.first { $0.name == "L10nSamples.swift" })
        #expect(joined.contents.contains("= part1 + part2 + part3\n"))
    }

    @Test("a part holding a single call leaves it without the comma swift-format refuses after a lone element")
    func loneSampleHasNoComma() throws {
        let entries = (0...AccessorRenderer.samplesPerFile).map {
            CatalogEntry(
                key: "companion.many.key\($0)", sourceKeys: [], arguments: [], sourceText: "", localizations: [:])
        }
        let files = try AccessorRenderer.samplesFiles(entries)
        let lone = try #require(files.first { $0.name == "L10nSamples+Part2.swift" })
        #expect(lone.contents.contains("        L10n.Companion.Many.key350\n    ]"))
        let full = try #require(files.first { $0.name == "L10nSamples+Part1.swift" })
        #expect(full.contents.contains("        L10n.Companion.Many.key349,\n    ]"))
    }

    @Test("a namespace of plain strings with nothing below it can be read by a key the server sends")
    func keyedLookup() throws {
        let (_, files) = try generated()
        let composer = try text(files, "Sources/DravrStrings/Generated/L10n+CompanionThreadComposer.swift")
        #expect(composer.contains("public static func named(_ key: String) -> LocalizedStringResource? {"))
        // A namespace of one string keeps its one-element literal on one line, as swift-format does.
        #expect(composer.contains(#"["companion.thread.composer.send": Self.send][key]"#))
        let common = try text(files, "Sources/DravrStrings/Generated/L10n+Common.swift")
        #expect(common.contains(#"["common.cancel": Self.cancel][key]"#))
        // A namespace with a string that takes arguments, or with a namespace below it, has none.
        let rooms = try text(files, "Sources/DravrStrings/Generated/L10n+CompanionRooms.swift")
        #expect(!rooms.contains("func named("))
        let thread = try text(files, "Sources/DravrStrings/Generated/L10n+CompanionThread.swift")
        #expect(!thread.contains("func named("))
    }

    @Test("a plain string named like the lookup is refused rather than shadowed")
    func lookupCollision() {
        let entries = Fixture.locales.map { locale in
            LocaleCatalogue(
                locale: locale, strings: ["companion.keyed.named": "Named", "companion.keyed.other": "Other"])
        }
        #expect(throws: GeneratorError.self) {
            _ = try StringsGenerator.outputs(for: entries)
        }
    }

    @Test("every generated Swift file opens with the repository's header and stays under the line cap")
    func headersAndLength() throws {
        let (_, files) = try generated()
        let swiftFiles = files.filter { $0.key.hasSuffix(".swift") }
        #expect(swiftFiles.count == 8)
        for (path, data) in swiftFiles {
            let source = try #require(String(bytes: data, encoding: .utf8))
            let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
            #expect(lines.count <= AccessorRenderer.lineCap, "\(path)")
            #expect(lines[0].hasPrefix("// ABOUTME: ") && lines[1].hasPrefix("// ABOUTME: "), "\(path)")
            #expect(lines[3] == "// SPDX-License-Identifier: MIT OR Apache-2.0", "\(path)")
        }
    }

    @Test("two runs over the same input write the same bytes")
    func determinism() throws {
        let first = try generated()
        let second = try generated()
        #expect(first.files == second.files)
        #expect(first.files.count == 9)
    }

    @Test("the order keys arrive in does not change the output")
    func orderIndependence() throws {
        let keys = Array(Fixture.english.keys).filter { $0 != "admin.secret" }
        func outputs(_ order: [String]) throws -> [String: String] {
            let catalogues = Fixture.locales.map { locale in
                var strings: [String: String] = [:]
                for key in order { strings[key] = Fixture.english[key] }
                return LocaleCatalogue(locale: locale, strings: strings)
            }
            return try StringsGenerator.outputs(for: catalogues).files
        }
        #expect(try outputs(keys.sorted()) == outputs(keys.sorted().reversed()))
    }

    @Test("a run removes the accessor file of a namespace that left the catalogue")
    func staleFiles() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.vendor()
        let stale = fixture.package.appending(path: "Sources/DravrStrings/Generated/L10n+Gone.swift")
        try FileStore.write("// stale\n", to: stale)
        _ = try StringsGenerator.generate(design: fixture.design, package: fixture.package)
        #expect(!FileManager.default.fileExists(atPath: stale.path))
    }

    @Test("a namespace too long for one file continues in numbered files")
    func longNamespace() throws {
        var strings: [String: String] = [:]
        for index in 0..<150 { strings["big.key\(index)"] = "Text \(index)" }
        let catalogues = Fixture.locales.map { LocaleCatalogue(locale: $0, strings: strings) }
        let files = try StringsGenerator.outputs(for: catalogues).files
        let parts = files.keys.filter { $0.contains("L10n+Big") }.sorted()
        #expect(parts.count > 1)
        #expect(parts.contains("Sources/DravrStrings/Generated/L10n+Big+2.swift"))
        let continuation = try #require(files["Sources/DravrStrings/Generated/L10n+Big+2.swift"])
        #expect(continuation.contains("extension L10n.Big {"))
        #expect(!continuation.contains("public enum"))
        for part in parts {
            let lines = try #require(files[part]).split(separator: "\n", omittingEmptySubsequences: false).count
            #expect(lines <= AccessorRenderer.lineCap, "\(part) has \(lines) lines")
        }
        let accessors = parts.compactMap { files[$0] }.joined().components(separatedBy: "public static var ").count - 1
        #expect(accessors == 150)
    }

    @Test("an accessor too wide for one line breaks its parameters and its call, as swift-format keeps them")
    func longSignature() throws {
        let strings = [
            "usage.used.messageQuota": "Used {{percent}}% ({{current}}/{{limit}}), resets at {{time}}.",
            "usage.used.everySlot": "{{firstParticipantNames}}, {{secondParticipantName}}, {{thirdParticipantNames}}",
        ]
        let catalogues = Fixture.locales.map { LocaleCatalogue(locale: $0, strings: strings) }
        let files = try StringsGenerator.outputs(for: catalogues).files
        let source = try #require(files["Sources/DravrStrings/Generated/L10n+UsageUsed.swift"])
        let lines = source.split(separator: "\n").map(String.init)
        #expect(lines.allSatisfy { $0.count <= 120 }, "\(lines.filter { $0.count > 120 })")
        #expect(lines.contains("        public static func messageQuota("))
        #expect(lines.contains("            percent: String, current: String, limit: String, time: String"))
        #expect(lines.filter { $0 == "        ) -> LocalizedStringResource {" }.count == 2)
        let quotaCall = #"L10n.text("usage.used.messageQuota", "\(percent) \(current) \(limit) \(time)")"#
        #expect(lines.contains("            " + quotaCall))
        #expect(lines.contains("            L10n.text("))
        let slots = #""\(firstParticipantNames) \(secondParticipantName) \(thirdParticipantNames)")"#
        #expect(lines.contains(#"                "usage.used.everySlot", "# + slots))
    }

    @Test("keys in other spellings become Swift identifiers")
    func naming() {
        #expect(SwiftNaming.typeName("accountDeletion") == "AccountDeletion")
        #expect(SwiftNaming.typeName("agent-add") == "AgentAdd")
        #expect(SwiftNaming.memberName("owns_coaching_group") == "ownsCoachingGroup")
        #expect(SwiftNaming.memberName("placeholderGroup") == "placeholderGroup")
        #expect(SwiftNaming.memberName("default") == "`default`")
        #expect(SwiftNaming.argumentName(Placeholder(name: "0", kind: .text)) == "value0")
    }

    @Test("two keys that map to one accessor are refused")
    func accessorCollision() {
        let strings = ["a.some_key": "one", "a.someKey": "two"]
        let catalogues = Fixture.locales.map { LocaleCatalogue(locale: $0, strings: strings) }
        #expect(throws: GeneratorError.accessorCollision(path: "L10n.A.someKey")) {
            try StringsGenerator.outputs(for: catalogues)
        }
    }

    @Test("an empty catalogue writes nothing and fails")
    func emptyOutput() {
        #expect(throws: GeneratorError.emptyOutput) {
            try StringsGenerator.outputs(for: [])
        }
        #expect(throws: GeneratorError.emptyOutput) {
            try StringsGenerator.outputs(for: Fixture.locales.map { LocaleCatalogue(locale: $0, strings: [:]) })
        }
    }

    @Test("a missing design directory fails, naming the file it could not read")
    func missingDesign() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        #expect {
            try StringsGenerator.generate(design: fixture.root.appending(path: "absent"), package: fixture.package)
        } throws: { error in
            guard case .unreadable(let path, _) = error as? GeneratorError else { return false }
            return path.hasSuffix("absent/strings.lock.json")
        }
    }
}
