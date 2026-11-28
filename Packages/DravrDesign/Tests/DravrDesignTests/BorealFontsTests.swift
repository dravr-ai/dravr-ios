// ABOUTME: Proves the bundled fonts are the recorded upstream files, register with Core Text and load by name.
// ABOUTME: Also covers the registration error paths, which the live font manager does not produce on a healthy bundle.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreText
import CryptoKit
import Foundation
import OSLog
import Testing

@testable import DravrDesign

/// The shape of `Resources/Fonts/fonts.lock.json`.
private struct FontLock: Decodable {
    struct Entry: Decodable {
        let file: String
        let postScriptName: String?
        let sha256: String
    }

    let fonts: [Entry]
    let licenses: [Entry]
}

/// Stands in for the font manager to reach its refusal, which the live one never gives for the
/// bundled files. It refuses exactly as `CoreTextFontRegistrar` reports a refusal.
private struct RefusingRegistrar: FontRegistering {
    func register(_ face: BorealFontFace, at url: URL) throws(FontRegistrationError) {
        throw .rejected(face, reason: "refused by the test")
    }
}

@Suite("Boreal fonts")
struct BorealFontsTests {
    private static let hexRadix = 16
    private static let probePointSize: CGFloat = 17

    private static func sha256(of url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { byte in
            let digits = String(byte, radix: hexRadix)
            return digits.count == 1 ? "0" + digits : digits
        }.joined()
    }

    private static func lock() throws -> FontLock {
        let url = try #require(Bundle.module.url(forResource: "fonts.lock", withExtension: "json"))
        return try JSONDecoder().decode(FontLock.self, from: try Data(contentsOf: url))
    }

    @Test("the lockfile records exactly the bundled faces")
    func lockRecordsEveryFace() throws {
        let recorded = try Self.lock().fonts.compactMap(\.postScriptName).sorted()
        #expect(recorded == BorealFontFace.allCases.map(\.postScriptName).sorted())
    }

    @Test("each bundled font file is the recorded upstream file", arguments: BorealFontFace.allCases)
    func fontFilesMatchTheirDigest(face: BorealFontFace) throws {
        let url = try #require(face.fileURL)
        let entry = try #require(try Self.lock().fonts.first { $0.postScriptName == face.postScriptName })
        #expect(entry.file == url.lastPathComponent)
        #expect(try Self.sha256(of: url) == entry.sha256)
    }

    @Test("both licence texts ship in the bundle, unmodified")
    func licencesShipUnmodified() throws {
        let urls = BorealFonts.licenseURLs
        #expect(urls.count == 2)
        let entries = try Self.lock().licenses
        for url in urls {
            let entry = try #require(entries.first { $0.file == url.lastPathComponent })
            #expect(try Self.sha256(of: url) == entry.sha256)
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(text.contains("SIL OPEN FONT LICENSE Version 1.1"))
        }
    }

    @Test("registered faces load by their PostScript name", arguments: BorealFontFace.allCases)
    func registeredFacesLoad(face: BorealFontFace) throws {
        try BorealFonts.register()
        let font = CTFontCreateWithName(face.postScriptName as CFString, Self.probePointSize, nil)
        // Core Text substitutes another face for an unknown name, so the name it reports is the proof.
        #expect(CTFontCopyPostScriptName(font) as String == face.postScriptName)
    }

    @Test("the mono faces are monospaced and the brand face is not")
    func monoFacesAreMonospaced() throws {
        try BorealFonts.register()
        func isMonospaced(_ face: BorealFontFace) -> Bool {
            let font = CTFontCreateWithName(face.postScriptName as CFString, Self.probePointSize, nil)
            return CTFontGetSymbolicTraits(font).contains(.traitMonoSpace)
        }
        #expect(isMonospaced(.monoRegular))
        #expect(isMonospaced(.monoMedium))
        #expect(!isMonospaced(.brandSemibold))
    }

    @Test("registering twice succeeds")
    func registrationIsRepeatable() throws {
        try BorealFonts.register()
        try BorealFonts.register()
    }

    @Test("a refusal names the face and the reason")
    func refusalIsReported() {
        #expect(throws: FontRegistrationError.rejected(.monoRegular, reason: "refused by the test")) {
            try BorealFonts.register(using: RefusingRegistrar())
        }
    }

    @Test("a launch registers the faces, and reports a refusal without throwing")
    func launchRegistrationNeverThrows() {
        let logger = Logger(subsystem: "ai.dravr.app.tests", category: "design")
        BorealFonts.registerAtLaunch(reportingTo: logger, using: RefusingRegistrar())
        BorealFonts.registerAtLaunch(reportingTo: logger)
        for face in BorealFontFace.allCases {
            let font = CTFontCreateWithName(face.postScriptName as CFString, Self.probePointSize, nil)
            #expect(CTFontCopyPostScriptName(font) as String == face.postScriptName)
        }
    }

    @Test("the live registrar rejects a file that is not a font")
    func liveRegistrarRejectsANonFont() throws {
        let license = try #require(BorealFonts.licenseURLs.first)
        #expect {
            try CoreTextFontRegistrar().register(.monoRegular, at: license)
        } throws: { error in
            guard case .rejected(.monoRegular, _) = error as? FontRegistrationError else {
                return false
            }
            return true
        }
    }
}
