// ABOUTME: Parsing of the token file: what is read, in which order, and every input the generator refuses.
// ABOUTME: Name mapping is covered here too: a token key is the asset name and, with two exceptions, the Swift member.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing
import TokenGeneratorCore

@Suite("Token file parsing")
struct TokenDocumentTests {
    @Test("colours come out by group, then by name")
    func coloursAreOrdered() throws {
        let document = try Fixture.document()
        #expect(
            document.colors.map(\.name.assetName) == [
                "background", "onPrimary", "primary", "markInk", "activity", "success", "onActivityContainer",
                "ghostBorder", "ghostBorderFaint",
            ])
        #expect(
            document.colors.map(\.group) == [
                .scheme, .scheme, .scheme, .brand, .pillars, .feedback, .boundInks, .hairlines, .hairlines,
            ])
    }

    @Test("a colour keeps its channels and its alpha in each scheme")
    func colourValuesAreKept() throws {
        let document = try Fixture.document()
        let primary = try #require(document.colors.first { $0.name.assetName == "primary" })
        #expect([primary.color.light.red, primary.color.light.green, primary.color.light.blue] == [0x25, 0x5F, 0x4D])
        #expect([primary.color.dark.red, primary.color.dark.green, primary.color.dark.blue] == [0xA3, 0xD0, 0xBE])
        #expect(primary.color.light.alpha == 1)
        let hairline = try #require(document.colors.first { $0.name.assetName == "ghostBorder" })
        #expect(hairline.color.light.alpha == 0.4)
        #expect(hairline.color.dark.alpha == 0.22)
        #expect(hairline.color.dark.blue == 0xC3)
    }

    @Test("scales come out ascending, with the type constants")
    func scalesAreAscending() throws {
        let document = try Fixture.document()
        #expect(document.spacing.map(\.name.assetName) == ["xs", "sm", "md", "lg", "xl", "xxl"])
        #expect(document.spacing.map(\.value) == [4, 8, 16, 24, 32, 48])
        #expect(document.radius.map(\.name.assetName) == ["sm", "md", "lg", "xl", "full"])
        #expect(document.fontWeights.map(\.value) == [400, 500, 600, 700])
        #expect(document.brandTrackingEm == 0.15)
    }

    @Test("the repository's own token file parses, with every group present")
    func repositoryTokenFileParses() throws {
        let file = Fixture.repositoryTokensDirectory.appending(path: TokenLock.tokenFileName)
        let document = try TokenDocument.parse(try Data(contentsOf: file))
        #expect(Set(document.colors.map(\.group)) == Set(ColorGroup.allCases))
        #expect(document.colors.count >= 60)
    }

    @Test(
        "a hex that is not #rrggbb is refused",
        arguments: ["255f4d", "#255f4", "#" + String(repeating: "f", count: 8), "#zzzzzz", ""])
    func invalidHexIsRefused(hex: String) throws {
        let file = try Fixture.tokenFile(
            setting: ["colors", "scheme", "primary", "light"], to: ["hex": hex, "alpha": 1])
        #expect(throws: TokenGeneratorError.invalidHex(hex)) {
            try TokenDocument.parse(file)
        }
    }

    @Test("every alpha the catalog can write exactly is accepted", arguments: [0, 0.001, 0.055, 0.14, 0.22, 0.999, 1])
    func wholeThousandthsAreAccepted(alpha: Double) throws {
        let color = try TokenColor(hex: "#" + String(repeating: "0", count: 6), alpha: alpha)
        #expect(Double(color.alphaThousandths) / 1000 == alpha)
        #expect(Double(ColorSetRenderer.alpha(thousandths: color.alphaThousandths)) == alpha)
    }

    @Test(
        "an alpha outside 0...1, or finer than the catalog's three decimals, is refused",
        arguments: [-0.1, 1.5, 0.0625, 0.0004, 0.9996])
    func invalidAlphaIsRefused(alpha: Double) throws {
        let file = try Fixture.tokenFile(setting: ["colors", "scheme", "primary", "dark", "alpha"], to: alpha)
        #expect(throws: TokenGeneratorError.invalidAlpha(alpha)) {
            try TokenDocument.parse(file)
        }
    }

    @Test("a colour group the generator has no section for is refused, not dropped")
    func unknownGroupIsRefused() throws {
        let file = try Fixture.tokenFile(setting: ["colors", "washes"], to: [String: Any]())
        #expect(throws: TokenGeneratorError.unknownColorGroup("washes")) {
            try TokenDocument.parse(file)
        }
    }

    @Test("a token file with no colour is refused")
    func emptyColoursAreRefused() throws {
        let file = try Fixture.tokenFile(setting: ["colors"], to: [String: Any]())
        #expect(throws: TokenGeneratorError.noColors) {
            try TokenDocument.parse(file)
        }
    }

    @Test("an empty scale is refused", arguments: ["spacing", "radius"])
    func emptyScaleIsRefused(scale: String) throws {
        let file = try Fixture.tokenFile(setting: [scale], to: [String: Any]())
        #expect(throws: TokenGeneratorError.emptyScale(scale)) {
            try TokenDocument.parse(file)
        }
    }

    @Test("a missing section is a malformed input", arguments: ["colors", "typography", "spacing", "radius"])
    func missingSectionIsMalformed(section: String) throws {
        let file = try Fixture.tokenFile(setting: [section], to: nil)
        #expect {
            try TokenDocument.parse(file)
        } throws: { error in
            guard case .malformedInput = error as? TokenGeneratorError else {
                return false
            }
            return true
        }
    }

    @Test("bytes that are not JSON are a malformed input")
    func nonJSONIsMalformed() {
        #expect {
            try TokenDocument.parse(Data("not json".utf8))
        } throws: { error in
            guard case .malformedInput = error as? TokenGeneratorError else {
                return false
            }
            return true
        }
    }

    @Test("two colours whose names differ only by case are refused, across groups")
    func caseCollisionIsRefused() throws {
        let file = try Fixture.tokenFile(setting: ["colors", "pillars", "onprimary"], to: try Fixture.colour())
        #expect(throws: TokenGeneratorError.duplicateTokenName("onprimary")) {
            try TokenDocument.parse(file)
        }
    }

    @Test("two steps that spell the same Swift member are refused")
    func memberCollisionIsRefused() throws {
        let file = try Fixture.tokenFile(setting: ["spacing", "small"], to: 9)
        #expect(throws: TokenGeneratorError.duplicateTokenName("small")) {
            try TokenDocument.parse(file)
        }
    }
}

@Suite("Token name mapping")
struct TokenNameTests {
    @Test(
        "a token key is the asset name and the Swift member",
        arguments: ["primary", "surfaceContainerLow", "onActivityContainer", "ghostBorderFaint", "full"])
    func keyIsKept(key: String) throws {
        let name = try TokenName(key)
        #expect(name.assetName == key)
        #expect(name.swiftIdentifier == key)
        #expect(name.description == key)
    }

    @Test(
        "a size abbreviation keeps its asset name and is spelled out as a member",
        arguments: zip(
            ["xs", "sm", "md", "lg", "xl", "xxl"],
            ["extraSmall", "small", "medium", "large", "extraLarge", "extraExtraLarge"]))
    func sizeAbbreviationIsSpelledOut(key: String, member: String) throws {
        let name = try TokenName(key)
        #expect(name.assetName == key)
        #expect(name.swiftIdentifier == member)
    }

    @Test("a Swift keyword is declared in backticks", arguments: ["default", "case", "self", "true"])
    func keywordIsEscaped(key: String) throws {
        #expect(try TokenName(key).swiftIdentifier == "`\(key)`")
    }

    @Test(
        "a key that cannot be an identifier is refused",
        arguments: ["", "Primary", "on-primary", "on_primary", "1st", "ab", "a", "café", "a b", "a/b", "../x"])
    func invalidKeyIsRefused(key: String) {
        #expect(throws: TokenGeneratorError.invalidTokenName(key)) {
            try TokenName(key)
        }
    }

    @Test("an invalid colour name in the token file is refused")
    func invalidNameInFileIsRefused() throws {
        let file = try Fixture.tokenFile(setting: ["colors", "brand", "mark-ink"], to: try Fixture.colour())
        #expect(throws: TokenGeneratorError.invalidTokenName("mark-ink")) {
            try TokenDocument.parse(file)
        }
    }
}
