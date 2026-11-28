// ABOUTME: Renders one colour token as an asset catalog colour set: Contents.json with a light and a dark appearance.
// ABOUTME: Channels are written as 8-bit sRGB hex and the alpha as exact thousandths, so no value is rounded on the way out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Renders asset catalog `Contents.json` files.
///
/// The JSON is produced by `JSONEncoder` with sorted keys, so the bytes depend only on the token
/// values: two runs over the same input write identical files.
public enum ColorSetRenderer {
    /// The `Contents.json` of the catalog directory itself.
    ///
    /// - Throws: `TokenGeneratorError.encoding` when the JSON cannot be produced.
    public static func catalogContents() throws(TokenGeneratorError) -> Data {
        try encode(CatalogContents(info: .xcode))
    }

    /// The `Contents.json` of one `.colorset`: the light value for any appearance, then the dark one.
    ///
    /// - Throws: `TokenGeneratorError.encoding` when the JSON cannot be produced.
    public static func colorSetContents(_ color: SchemeColor) throws(TokenGeneratorError) -> Data {
        try encode(
            ColorSetContents(
                colors: [
                    ColorEntry(appearances: nil, color: ColorValue(color.light), idiom: universalIdiom),
                    ColorEntry(appearances: [.dark], color: ColorValue(color.dark), idiom: universalIdiom),
                ],
                info: .xcode
            )
        )
    }

    /// An 8-bit channel as the catalog spells it: `0x25`.
    public static func channel(_ value: UInt8) -> String {
        let digits = String(value, radix: hexRadix, uppercase: true)
        return "0x" + String(repeating: "0", count: channelDigitCount - digits.count) + digits
    }

    /// An alpha in thousandths as the catalog spells it: three decimals, `400` is `0.400`.
    public static func alpha(thousandths: Int) -> String {
        let fraction = String(thousandths % alphaScale)
        let padding = String(repeating: "0", count: alphaDecimals - fraction.count)
        return "\(thousandths / alphaScale).\(padding)\(fraction)"
    }

    private static let universalIdiom = "universal"
    private static let hexRadix = 16
    private static let channelDigitCount = 2
    private static let alphaDecimals = 3
    private static let alphaScale = 1000

    private static func encode(_ value: some Encodable) throws(TokenGeneratorError) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            return try encoder.encode(value) + Data("\n".utf8)
        } catch {
            throw .encoding(String(describing: error))
        }
    }
}

private struct Info: Encodable {
    let author: String
    let version: Int

    static let xcode = Self(author: "xcode", version: 1)
}

private struct CatalogContents: Encodable {
    let info: Info
}

private struct ColorSetContents: Encodable {
    let colors: [ColorEntry]
    let info: Info
}

private struct ColorEntry: Encodable {
    let appearances: [Appearance]?
    let color: ColorValue
    let idiom: String
}

private struct Appearance: Encodable {
    let appearance: String
    let value: String

    static let dark = Self(appearance: "luminosity", value: "dark")
}

private struct ColorValue: Encodable {
    let colorSpace: String
    let components: Components

    init(_ color: TokenColor) {
        colorSpace = "srgb"
        components = Components(
            alpha: ColorSetRenderer.alpha(thousandths: color.alphaThousandths),
            blue: ColorSetRenderer.channel(color.blue),
            green: ColorSetRenderer.channel(color.green),
            red: ColorSetRenderer.channel(color.red)
        )
    }

    private enum CodingKeys: String, CodingKey {
        case colorSpace = "color-space"
        case components
    }
}

private struct Components: Encodable {
    let alpha: String
    let blue: String
    let green: String
    let red: String
}
