// ABOUTME: Registers the bundled faces with the system and names their licence texts for the acknowledgements screen.
// ABOUTME: A target calls registerAtLaunch(reportingTo:) once; until then the custom type styles fall back to a system font.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation
public import OSLog

/// The fonts DravrDesign ships.
///
/// ```swift
/// // once, when the app, the widget or the watch app launches
/// BorealFonts.registerAtLaunch(reportingTo: Log.logger(.design))
/// ```
public enum BorealFonts {
    /// Registers every bundled face for this process at launch, and reports a refusal to `logger`.
    ///
    /// Registration is per process, so each bundle that draws a bundled face calls this once before
    /// its first view. A face the system refused is drawn in a system face, so the launch goes on:
    /// the refusal is logged, never thrown.
    public static func registerAtLaunch(
        reportingTo logger: Logger,
        using registrar: any FontRegistering = CoreTextFontRegistrar()
    ) {
        do {
            try register(using: registrar)
        } catch {
            // The error names a font face and the system's reason, never user data.
            let reason = String(describing: error)
            logger.error("Bundled fonts not registered: \(reason, privacy: .public)")
        }
    }

    /// Registers every bundled face for this process.
    ///
    /// - Throws: `FontRegistrationError` naming the first face that is missing from the bundle or
    ///   that the system refused.
    public static func register(
        using registrar: any FontRegistering = CoreTextFontRegistrar()
    ) throws(FontRegistrationError) {
        for face in BorealFontFace.allCases {
            guard let url = face.fileURL else {
                throw .missingResource(face)
            }
            try registrar.register(face, at: url)
        }
    }

    /// The SIL Open Font License texts of the bundled families, to show with the app's acknowledgements.
    public static var licenseURLs: [URL] {
        licenseResources.compactMap { Bundle.module.url(forResource: $0, withExtension: licenseExtension) }
    }

    private static let licenseResources = ["OFL-JetBrainsMono", "OFL-SchibstedGrotesk"]
    private static let licenseExtension = "txt"
}
