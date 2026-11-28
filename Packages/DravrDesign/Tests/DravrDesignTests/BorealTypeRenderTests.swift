// ABOUTME: Draws the four type-rule modifiers and measures the result: the face, the tracking, the line height, the size.
// ABOUTME: A modifier that stopped applying its face or stopped following the text size fails here, not on a device.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreText
import SwiftUI
import Testing

@testable import DravrDesign

/// What a view measures when SwiftUI lays it out at its ideal size.
@MainActor
private func measure(_ view: some View) throws -> CGSize {
    var measured: CGSize?
    ImageRenderer(content: view.fixedSize()).render { size, _ in
        measured = size
    }
    let size = try #require(measured)
    try #require(size.width > 0 && size.height > 0)
    return size
}

/// The width Core Text gives `text` set in `face` at `pointSize`, without tracking.
private func advance(of text: String, in face: BorealFontFace, pointSize: CGFloat) -> CGFloat {
    let font = CTFontCreateWithName(face.postScriptName as CFString, pointSize, nil)
    let attributed = NSAttributedString(
        string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
    return CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil)
}

/// The size this platform gives the system font of `textStyle` at a Dynamic Type size.
private func systemPointSize(_ textStyle: Font.TextStyle, at dynamicTypeSize: DynamicTypeSize = .large) -> CGFloat {
    var environment = EnvironmentValues()
    environment.dynamicTypeSize = dynamicTypeSize
    return Font.system(textStyle).resolve(in: environment.fontResolutionContext).pointSize
}

@MainActor
@Suite("Boreal type rules, drawn")
struct BorealTypeRenderTests {
    /// Layout rounds a text's size up to a whole point, so a drawn length is its typographic
    /// length or up to one point more.
    private static let tolerance: CGFloat = 1.01

    private static func isDrawn(_ drawn: CGFloat, from typographic: CGFloat) -> Bool {
        drawn >= typographic - 0.01 && drawn <= typographic + tolerance
    }
    private static let wordmark = "DRAVR"

    init() throws {
        try BorealFonts.register()
    }

    @Test(
        "a compared number takes the same width whatever its glyphs are",
        arguments: [BorealNumberWeight.regular, .medium])
    func numbersShareOneAdvance(weight: BorealNumberWeight) throws {
        let ones = try measure(Text(verbatim: "1111").borealNumber(.body, weight: weight))
        let wides = try measure(Text(verbatim: "WWWW").borealNumber(.body, weight: weight))
        let narrows = try measure(Text(verbatim: "iiii").borealNumber(.body, weight: weight))
        #expect(ones.width == wides.width)
        #expect(ones.width == narrows.width)
        // The system face a missing registration would fall back to is proportional.
        let fallback = try measure(Text(verbatim: "WWWW").borealText(.body))
        let fallbackNarrow = try measure(Text(verbatim: "iiii").borealText(.body))
        #expect(fallback.width != fallbackNarrow.width)
    }

    @Test(
        "a compared number is JetBrains Mono at the size the platform gives its role",
        arguments: BorealTextStyle.allCases)
    func numbersTakeThePlatformSize(style: BorealTextStyle) throws {
        let text = "12:34.5"
        let drawn = try measure(Text(verbatim: text).borealNumber(style))
        let expected = advance(of: text, in: .monoRegular, pointSize: systemPointSize(style.textStyle))
        #expect(Self.isDrawn(drawn.width, from: expected))
    }

    @Test("a larger role draws a larger number")
    func largerRolesDrawLargerNumbers() throws {
        let caption = try measure(Text(verbatim: "42").borealNumber(.caption))
        let title = try measure(Text(verbatim: "42").borealNumber(.largeTitle))
        #expect(title.width > caption.width)
        #expect(title.height > caption.height)
    }

    @Test("the wordmark is Schibsted Grotesk SemiBold, tracked at the brand's letter-spacing")
    func wordmarkIsTracked() throws {
        let pointSize = systemPointSize(.callout)
        let untracked = advance(of: Self.wordmark, in: .brandSemibold, pointSize: pointSize)
        let tracking = pointSize * BorealTokens.Typography.brandTrackingEm
        let drawn = try measure(Text(verbatim: Self.wordmark).borealWordmark())
        #expect(tracking > 1)
        // Tracking follows every glyph; whether the last one's is kept in the width is the layout's choice.
        let glyphs = CGFloat(Self.wordmark.count)
        #expect(drawn.width >= untracked + (glyphs - 1) * tracking - 0.01)
        #expect(drawn.width <= untracked + glyphs * tracking + Self.tolerance)
    }

    @Test("the wordmark's tracking grows with the role it is set at")
    func wordmarkTrackingIsProportional() throws {
        let small = try measure(Text(verbatim: Self.wordmark).borealWordmark(.caption))
        let large = try measure(Text(verbatim: Self.wordmark).borealWordmark(.largeTitle))
        let ratio = systemPointSize(.largeTitle) / systemPointSize(.caption)
        #expect(abs(large.width / small.width - ratio) < 0.05)
    }

    @Test("the onboarding headline sits on a 32 pt line at the default size")
    func headlineLineHeight() throws {
        let one = try measure(Text(verbatim: "Dravr").borealOnboardingHeadline())
        let two = try measure(Text(verbatim: "Dravr\nDravr").borealOnboardingHeadline())
        #expect(one.height == BorealBrandType.onboardingHeadlineLineHeight)
        #expect(two.height == 2 * BorealBrandType.onboardingHeadlineLineHeight)
    }

    @Test("the onboarding headline is Schibsted Grotesk SemiBold at 26 pt at the default size")
    func headlineFace() throws {
        let text = "Dravr"
        let drawn = try measure(Text(verbatim: text).borealOnboardingHeadline())
        let expected = advance(
            of: text, in: .brandSemibold, pointSize: BorealBrandType.onboardingHeadlinePointSize)
        #expect(Self.isDrawn(drawn.width, from: expected))
    }

    #if os(iOS)
        private static let accessibilitySize = DynamicTypeSize.accessibility3

        @Test("a compared number grows with the person's text size, in step with the system font")
        func numbersFollowDynamicType() throws {
            let text = "12:34.5"
            let standard = try measure(Text(verbatim: text).borealNumber(.body))
            let large = try measure(
                Text(verbatim: text).borealNumber(.body).environment(\.dynamicTypeSize, Self.accessibilitySize))
            let expected = advance(
                of: text, in: .monoRegular, pointSize: systemPointSize(.body, at: Self.accessibilitySize))
            #expect(large.width > standard.width)
            #expect(Self.isDrawn(large.width, from: expected))
        }

        @Test("the wordmark and the onboarding headline grow with the person's text size")
        func brandTypeFollowsDynamicType() throws {
            let wordmark = try measure(Text(verbatim: Self.wordmark).borealWordmark())
            let largeWordmark = try measure(
                Text(verbatim: Self.wordmark).borealWordmark().environment(\.dynamicTypeSize, Self.accessibilitySize))
            #expect(largeWordmark.width > wordmark.width)

            let headline = try measure(Text(verbatim: "Dravr").borealOnboardingHeadline())
            let largeHeadline = try measure(
                Text(verbatim: "Dravr").borealOnboardingHeadline()
                    .environment(\.dynamicTypeSize, Self.accessibilitySize))
            #expect(largeHeadline.width > headline.width)
            // The line height is scaled with the size, so the 26-on-32 ratio holds.
            let ratio = BorealBrandType.onboardingHeadlineLineHeight / BorealBrandType.onboardingHeadlinePointSize
            let scaledPointSize =
                BorealBrandType.onboardingHeadlinePointSize * largeHeadline.height
                / BorealBrandType.onboardingHeadlineLineHeight
            let expected = advance(of: "Dravr", in: .brandSemibold, pointSize: scaledPointSize)
            #expect(largeHeadline.height > headline.height)
            #expect(abs(largeHeadline.height / scaledPointSize - ratio) < 0.01)
            #expect(abs(largeHeadline.width - expected) <= 2 * Self.tolerance)
        }
    #endif
}
