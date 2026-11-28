// ABOUTME: The vendored boreal-tokens.json as validated values: grouped light/dark colours and the numeric scales.
// ABOUTME: Decoding is where a malformed colour, an unknown group or an empty file is refused.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// One colour of the token file: 8-bit sRGB channels and the alpha it is drawn at.
public struct TokenColor: Equatable, Sendable, Decodable {
    /// The red channel, 0...255.
    public let red: UInt8
    /// The green channel, 0...255.
    public let green: UInt8
    /// The blue channel, 0...255.
    public let blue: UInt8
    /// The alpha the colour is drawn at, 0...1, a whole number of thousandths.
    public let alpha: Double

    /// The alpha in thousandths, 0...1000. It is exact: a finer alpha is refused when the colour is read.
    public var alphaThousandths: Int { Int((alpha * Self.alphaScale).rounded()) }

    private enum CodingKeys: String, CodingKey {
        case hex
        case alpha
    }

    private static let hexDigitCount = 6
    private static let hexRadix = 16
    private static let channelBits = 8
    private static let channelMask: UInt32 = 0xFF
    private static let alphaScale: Double = 1000

    /// Validates a `#rrggbb` string and an alpha.
    ///
    /// The asset catalog is written with three decimals of alpha. An alpha that needs more would be
    /// rounded on the way out, and the drift check would then call the rounded value correct, so it
    /// is refused here: the token changes upstream, or the written precision changes deliberately.
    ///
    /// - Throws: `TokenGeneratorError.invalidHex` or `.invalidAlpha`.
    public init(hex: String, alpha: Double) throws(TokenGeneratorError) {
        let digits = hex.dropFirst()
        guard hex.hasPrefix("#"), digits.count == Self.hexDigitCount, digits.allSatisfy(\.isHexDigit),
            let value = UInt32(digits, radix: Self.hexRadix)
        else {
            throw .invalidHex(hex)
        }
        guard (0...1).contains(alpha), (alpha * Self.alphaScale).rounded() / Self.alphaScale == alpha else {
            throw .invalidAlpha(alpha)
        }
        red = UInt8((value >> (Self.channelBits * 2)) & Self.channelMask)
        green = UInt8((value >> Self.channelBits) & Self.channelMask)
        blue = UInt8(value & Self.channelMask)
        self.alpha = alpha
    }

    /// Decodes `{ "hex": "#rrggbb", "alpha": 0.4 }`, validating both.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            hex: try container.decode(String.self, forKey: .hex),
            alpha: try container.decode(Double.self, forKey: .alpha)
        )
    }
}

/// A colour's value in each appearance.
public struct SchemeColor: Equatable, Sendable, Decodable {
    /// The value in the light appearance.
    public let light: TokenColor
    /// The value in the dark appearance.
    public let dark: TokenColor

    /// Pairs a light and a dark value.
    public init(light: TokenColor, dark: TokenColor) {
        self.light = light
        self.dark = dark
    }
}

/// The groups the token file sorts its scheme-paired colours into, in the order the output lists them.
public enum ColorGroup: String, CaseIterable, Sendable {
    /// The MD3 token tree.
    case scheme
    /// The primary's hover fill and the mark ink.
    case brand
    /// The four pillar hues.
    case pillars
    /// The feedback hues; `error` belongs to the MD3 tree.
    case feedback
    /// The ink each pillar and feedback hue binds when drawn as a tint.
    case boundInks
    /// The hairline ink of each scheme at each strength's alpha.
    case hairlines

    /// The heading the group's colours are listed under in the generated source.
    public var title: String {
        switch self {
        case .scheme: "MD3 scheme"
        case .brand: "Brand"
        case .pillars: "Pillars"
        case .feedback: "Feedback"
        case .boundInks: "Bound inks"
        case .hairlines: "Hairlines"
        }
    }
}

/// One named colour of the token file.
public struct ColorToken: Equatable, Sendable {
    /// The token's name: the asset name and the Swift member name.
    public let name: TokenName
    /// The group the token file lists it under.
    public let group: ColorGroup
    /// Its light and dark values.
    public let color: SchemeColor
}

/// One named step of a numeric scale.
public struct ScaleStep<Value: Equatable & Sendable>: Equatable, Sendable {
    /// The step's name, a Swift member name.
    public let name: TokenName
    /// The step's value.
    public let value: Value
}

/// Everything the generator reads from the token file.
public struct TokenDocument: Equatable, Sendable, Decodable {
    /// Every scheme-paired colour: groups in `ColorGroup` order, names sorted within a group.
    public let colors: [ColorToken]
    /// The spacing scale in points, ascending.
    public let spacing: [ScaleStep<Double>]
    /// The corner radius scale in points, ascending.
    public let radius: [ScaleStep<Double>]
    /// The font weights as CSS numbers, ascending.
    public let fontWeights: [ScaleStep<Int>]
    /// The wordmark's letter-spacing, in em.
    public let brandTrackingEm: Double

    private enum CodingKeys: String, CodingKey {
        case colors
        case typography
        case spacing
        case radius
    }

    private enum TypographyKeys: String, CodingKey {
        case fontWeight
        case brandTrackingEm
    }

    /// Decodes and validates the token file.
    ///
    /// - Throws: `TokenGeneratorError` for a value the generator refuses, `DecodingError` for a missing key.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let groups = try container.decode([String: [String: SchemeColor]].self, forKey: .colors)
        colors = try Self.colorTokens(groups)
        spacing = try Self.scale(try container.decode([String: Double].self, forKey: .spacing), named: "spacing")
        radius = try Self.scale(try container.decode([String: Double].self, forKey: .radius), named: "radius")
        let typography = try container.nestedContainer(keyedBy: TypographyKeys.self, forKey: .typography)
        fontWeights = try Self.scale(
            try typography.decode([String: Int].self, forKey: .fontWeight), named: "fontWeight")
        brandTrackingEm = try typography.decode(Double.self, forKey: .brandTrackingEm)
    }

    /// Reads a token file's bytes.
    ///
    /// - Throws: `TokenGeneratorError`; a JSON or shape error becomes `.malformedInput`.
    public static func parse(_ data: Data) throws(TokenGeneratorError) -> Self {
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch let error as TokenGeneratorError {
            throw error
        } catch {
            throw .malformedInput(String(describing: error))
        }
    }

    private static func colorTokens(
        _ groups: [String: [String: SchemeColor]]
    ) throws(TokenGeneratorError) -> [ColorToken] {
        for name in groups.keys.sorted() where ColorGroup(rawValue: name) == nil {
            throw .unknownColorGroup(name)
        }
        var tokens: [ColorToken] = []
        for group in ColorGroup.allCases {
            for (name, color) in (groups[group.rawValue] ?? [:]).sorted(by: { $0.key < $1.key }) {
                tokens.append(ColorToken(name: try TokenName(name), group: group, color: color))
            }
        }
        guard !tokens.isEmpty else {
            throw .noColors
        }
        try TokenName.requireUnique(tokens.map(\.name))
        return tokens
    }

    private static func scale<Value: Comparable & Sendable>(
        _ steps: [String: Value], named scaleName: String
    ) throws(TokenGeneratorError) -> [ScaleStep<Value>] {
        guard !steps.isEmpty else {
            throw .emptyScale(scaleName)
        }
        var scale: [ScaleStep<Value>] = []
        for (name, value) in steps.sorted(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
            scale.append(ScaleStep(name: try TokenName(name), value: value))
        }
        try TokenName.requireUnique(scale.map(\.name))
        return scale
    }
}
