// ABOUTME: Draws text in a bundled face on Dynamic Type: compared numbers, the wordmark and the onboarding headline.
// ABOUTME: A bundled face takes the size the system font of its text style has, so it grows exactly as SF does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreText
public import SwiftUI

/// The weight of a compared number.
public enum BorealNumberWeight: Sendable {
    /// JetBrains Mono Regular.
    case regular
    /// JetBrains Mono Medium, for the number a row is about.
    case medium

    var face: BorealFontFace {
        switch self {
        case .regular: .monoRegular
        case .medium: .monoMedium
        }
    }
}

extension BorealFontFace {
    /// The face at `pointSize`. Until the fonts are registered Core Text substitutes a system face.
    fileprivate func font(pointSize: CGFloat) -> Font {
        Font(CTFontCreateWithName(postScriptName as CFString, pointSize, nil))
    }
}

extension BorealTextStyle {
    /// JetBrains Mono at the size the system font of this role has in `context`, for a number set
    /// inside a run of text, where a view modifier cannot reach it.
    func numberFont(weight: BorealNumberWeight = .regular, in context: Font.Context) -> Font {
        weight.face.font(pointSize: font.resolve(in: context).pointSize)
    }
}

/// Sets text in a bundled face at the size the system font of a text style has here and now.
///
/// The size is read from the system font itself, resolved in the view's environment, and not from a
/// table of default sizes: a text style is larger on Apple Watch than on iPhone and smaller on the
/// Mac, and it moves with the person's text size. A number set in JetBrains Mono is therefore the
/// size of the SF text beside it on every platform and at every Dynamic Type size. Letter-spacing
/// is given in em so it stays proportional as the size changes.
struct TextStyleFaceModifier: ViewModifier {
    @Environment(\.fontResolutionContext) private var fontResolutionContext
    private let face: BorealFontFace
    private let textStyle: Font.TextStyle
    private let trackingEm: CGFloat

    init(face: BorealFontFace, textStyle: Font.TextStyle, trackingEm: CGFloat = 0) {
        self.face = face
        self.textStyle = textStyle
        self.trackingEm = trackingEm
    }

    func body(content: Content) -> some View {
        let pointSize = Font.system(textStyle).resolve(in: fontResolutionContext).pointSize
        return
            content
            .font(face.font(pointSize: pointSize))
            .tracking(pointSize * trackingEm)
    }
}

/// Sets text in a bundled face at a designed size and line height that follow Dynamic Type.
///
/// For the one text whose size is a design constant and not a text style's: the size and the line
/// height are scaled together by `ScaledMetric` relative to a text style, so the ratio between
/// them holds at every text size.
struct ScaledFaceModifier: ViewModifier {
    @ScaledMetric private var pointSize: CGFloat
    @ScaledMetric private var lineHeight: CGFloat
    private let face: BorealFontFace

    init(face: BorealFontFace, basePointSize: CGFloat, baseLineHeight: CGFloat, relativeTo textStyle: Font.TextStyle) {
        self.face = face
        _pointSize = ScaledMetric(wrappedValue: basePointSize, relativeTo: textStyle)
        _lineHeight = ScaledMetric(wrappedValue: baseLineHeight, relativeTo: textStyle)
    }

    func body(content: Content) -> some View {
        content
            .font(face.font(pointSize: pointSize))
            .lineHeight(.exact(points: lineHeight))
    }
}

/// The type constants of the two Schibsted Grotesk uses that the token file does not carry.
enum BorealBrandType {
    /// The onboarding headline is 26 pt on a 32 pt line at the default size.
    static let onboardingHeadlinePointSize: CGFloat = 26
    static let onboardingHeadlineLineHeight: CGFloat = 32
}

extension View {
    /// Sets a number that is read against other numbers (a pace, a load, a count in a table) in
    /// JetBrains Mono with tabular digits, at the size the platform gives a Boreal text role.
    ///
    /// ```swift
    /// Text(verbatim: row.pace).borealNumber(.subheadline, weight: .medium)
    /// ```
    public func borealNumber(_ style: BorealTextStyle = .body, weight: BorealNumberWeight = .regular) -> some View {
        modifier(TextStyleFaceModifier(face: weight.face, textStyle: style.textStyle))
            // Digits stay in fixed columns even when the face has not been registered and the system
            // substitutes another one.
            .monospacedDigit()
    }

    /// Sets the Dravr wordmark: Schibsted Grotesk SemiBold, tracked at the brand's letter-spacing,
    /// in the primary colour.
    public func borealWordmark(_ style: BorealTextStyle = .callout) -> some View {
        modifier(
            TextStyleFaceModifier(
                face: .brandSemibold, textStyle: style.textStyle,
                trackingEm: BorealTokens.Typography.brandTrackingEm)
        )
        .foregroundStyle(BorealTokens.Colors.primary)
    }

    /// Sets the onboarding headline, the one other use of Schibsted Grotesk: SemiBold, 26 pt on a
    /// 32 pt line at the default size, scaling with the title style.
    public func borealOnboardingHeadline() -> some View {
        modifier(
            ScaledFaceModifier(
                face: .brandSemibold, basePointSize: BorealBrandType.onboardingHeadlinePointSize,
                baseLineHeight: BorealBrandType.onboardingHeadlineLineHeight, relativeTo: .title)
        )
    }
}
