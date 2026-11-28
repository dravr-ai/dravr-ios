// ABOUTME: The boundary to the system's font manager: a protocol for registering a font file, and its Core Text conformance.
// ABOUTME: Registration is per process, so each target that draws text registers the fonts once at launch.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreText
public import Foundation

/// Why a bundled font could not be made available.
public enum FontRegistrationError: Error, Equatable, Sendable {
    /// The font file is not in the package bundle.
    case missingResource(BorealFontFace)
    /// The system refused the font file. Carries the system's description.
    case rejected(BorealFontFace, reason: String)
}

/// Makes a font file available to the current process.
public protocol FontRegistering: Sendable {
    /// Registers the font file at `url` for this process. Registering a file twice succeeds.
    ///
    /// - Throws: `FontRegistrationError.rejected` when the system refuses the file.
    func register(_ face: BorealFontFace, at url: URL) throws(FontRegistrationError)
}

/// The live registrar: Core Text's font manager, process scope.
public struct CoreTextFontRegistrar: FontRegistering {
    /// Creates the live registrar.
    public init() {}

    /// Registers the file with `CTFontManagerRegisterFontsForURL` in the process scope.
    ///
    /// - Throws: `FontRegistrationError.rejected` for any failure other than "already registered".
    public func register(_ face: BorealFontFace, at url: URL) throws(FontRegistrationError) {
        var failure: Unmanaged<CFError>?
        guard !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &failure) else {
            return
        }
        guard let error = failure?.takeRetainedValue() else {
            throw .rejected(face, reason: "the font manager gave no reason")
        }
        // A second launch path (an extension and its host, a preview) can register the same file
        // again; the face is available either way.
        guard CFErrorGetCode(error) != CTFontManagerError.alreadyRegistered.rawValue else {
            return
        }
        throw .rejected(face, reason: String(describing: CFErrorCopyDescription(error)))
    }
}
