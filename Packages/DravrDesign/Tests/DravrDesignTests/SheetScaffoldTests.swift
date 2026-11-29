// ABOUTME: Pins what a sheet is drawn on: the Boreal surface, resolved in the light and the dark appearance.
// ABOUTME: The panel is the screens' own surface in both themes, never the system's default sheet material.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

#if !os(watchOS)
    @Suite("Sheet scaffold")
    struct SheetScaffoldTests {
        @Test("a sheet is drawn on the Boreal surface in both appearances", arguments: [ColorScheme.light, .dark])
        func surfaceBackground(scheme: ColorScheme) {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            let background = SheetScaffold<EmptyView, EmptyView, EmptyView>.background.resolve(in: environment)
            #expect(background == BorealTokens.Colors.surface.resolve(in: environment))
            #expect(background.opacity == 1)
        }
    }
#endif
