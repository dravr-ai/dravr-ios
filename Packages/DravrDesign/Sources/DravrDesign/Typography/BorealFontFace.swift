// ABOUTME: The three font files DravrDesign bundles: JetBrains Mono Regular and Medium, Schibsted Grotesk SemiBold.
// ABOUTME: Each case names its file in the bundle and the PostScript name Core Text finds it by once registered.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// A font face bundled with the package.
///
/// Both families are licensed under the SIL Open Font License 1.1; the licence texts ship in the
/// bundle (`BorealFonts.licenseURLs`) because the licence must travel with the font files.
/// `Resources/Fonts/fonts.lock.json` records where each file came from and its SHA-256.
public enum BorealFontFace: String, CaseIterable, Sendable {
    /// JetBrains Mono Regular (400): compared numbers.
    case monoRegular = "JetBrainsMono-Regular"
    /// JetBrains Mono Medium (500): a compared number that carries emphasis.
    case monoMedium = "JetBrainsMono-Medium"
    /// Schibsted Grotesk SemiBold (600): the wordmark and the onboarding headline, nothing else.
    case brandSemibold = "SchibstedGrotesk-SemiBold"

    /// The name Core Text and SwiftUI find the face by. It is also the file's base name.
    public var postScriptName: String { rawValue }

    /// The font file in the package bundle, or `nil` when the bundle does not hold it.
    public var fileURL: URL? {
        Bundle.module.url(forResource: rawValue, withExtension: Self.fileExtension)
    }

    private static let fileExtension = "ttf"
}
