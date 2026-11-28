// ABOUTME: Test helper that resolves a colour set of the DravrDesign bundle to 8-bit sRGB in a given appearance.
// ABOUTME: It uses the platform's optional lookup, because a SwiftUI Color for a missing asset is not nil.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

@testable import DravrDesign

#if canImport(AppKit)
    import AppKit
#elseif canImport(UIKit)
    import UIKit
#endif

/// A colour as the asset catalog returned it: 8-bit sRGB channels and the alpha in thousandths.
struct ResolvedColor: Equatable {
    let red: Int
    let green: Int
    let blue: Int
    let alphaThousandths: Int

    private static let channelScale: CGFloat = 255
    private static let alphaScale: CGFloat = 1000

    private init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = Int((red * Self.channelScale).rounded())
        self.green = Int((green * Self.channelScale).rounded())
        self.blue = Int((blue * Self.channelScale).rounded())
        alphaThousandths = Int((alpha * Self.alphaScale).rounded())
    }

    init(red: Int, green: Int, blue: Int, alphaThousandths: Int) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alphaThousandths = alphaThousandths
    }

    /// The colour set `name` of the DravrDesign bundle in the light or the dark appearance, or
    /// `nil` when the bundle's catalog has no such colour.
    static func named(_ name: String, dark: Bool) -> Self? {
        #if canImport(AppKit)
            guard let color = NSColor(named: name, bundle: .module),
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            else {
                return nil
            }
            var resolved: Self?
            appearance.performAsCurrentDrawingAppearance {
                guard let srgb = color.usingColorSpace(.sRGB) else {
                    return
                }
                resolved = Self(
                    red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent,
                    alpha: srgb.alphaComponent)
            }
            return resolved
        #elseif canImport(UIKit)
            let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
            guard let color = UIColor(named: name, in: .module, compatibleWith: traits) else {
                return nil
            }
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            // A named colour is dynamic: its channels are those of the current traits until it is
            // resolved against the appearance asked for.
            guard color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
                return nil
            }
            return Self(red: red, green: green, blue: blue, alpha: alpha)
        #else
            return nil
        #endif
    }
}
