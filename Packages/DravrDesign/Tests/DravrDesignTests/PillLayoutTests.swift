// ABOUTME: Pins the pill buttons' colours and the two-pill row's layout choice, and the static-text trait of a progress note.
// ABOUTME: A disabled filled pill that falls below 4.5:1, or a row that stacks at the ordinary sizes, fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Pill buttons and rows")
struct PillLayoutTests {
    /// The WCAG 2 minimum for text at the size a pill sets its label.
    private static let minimumContrast = 4.5

    @Test("the two pills stack at the accessibility sizes only")
    func rowStacks() {
        #expect(!TwoPillRow.stacks(at: .large))
        #expect(!TwoPillRow.stacks(at: .xxxLarge))
        #expect(TwoPillRow.stacks(at: .accessibility1))
        #expect(TwoPillRow.stacks(at: .accessibility5))
    }

    @Test("a disabled filled pill is the secondary ink on the opaque grey, not a faded primary")
    func disabledFilledColours() {
        #expect(PillButtonBody.ink(for: .filled, isEnabled: false) == BorealTokens.Colors.onSurfaceVariant)
        #expect(PillButtonBody.fill(for: .filled, isEnabled: false) == BorealTokens.Colors.surfaceContainerHigh)
        #expect(PillButtonBody.ink(for: .filled, isEnabled: true) == BorealTokens.Colors.onPrimary)
        #expect(PillButtonBody.fill(for: .filled, isEnabled: true) == BorealTokens.Colors.primary)
    }

    @Test(
        "an outline pill keeps its ink when disabled and draws no fill",
        arguments: [BorealPillButtonStyle.Kind.tonal, .neutral, .destructive])
    func outlineKeepsInk(kind: BorealPillButtonStyle.Kind) {
        #expect(PillButtonBody.ink(for: kind, isEnabled: false) == PillButtonBody.ink(for: kind, isEnabled: true))
        #expect(PillButtonBody.fill(for: kind, isEnabled: false) == nil)
        #expect(PillButtonBody.fill(for: kind, isEnabled: true) == nil)
    }

    @Test("a disabled filled pill's label reads at 4.5:1 or more in both appearances", arguments: [false, true])
    func disabledFilledContrast(dark: Bool) throws {
        let ink = try #require(ResolvedColor.named("onSurfaceVariant", dark: dark))
        let fill = try #require(ResolvedColor.named("surfaceContainerHigh", dark: dark))
        #expect(ink.alphaThousandths == 1000)
        #expect(fill.alphaThousandths == 1000)
        let ratio = Self.contrast(ink, fill)
        #expect(ratio >= Self.minimumContrast, "contrast is \(ratio):1")
    }

    @Test("a progress note is static text, and a running one also updates as it goes")
    func progressNoteTraits() {
        #expect(ProgressNote.traits(for: .running) == [.isStaticText, .updatesFrequently])
        #expect(ProgressNote.traits(for: .finished) == .isStaticText)
        #expect(ProgressNote.traits(for: .failed(spokenStatus: "Failed")) == .isStaticText)
    }

    /// The WCAG 2 contrast ratio of two opaque colours.
    private static func contrast(_ first: ResolvedColor, _ second: ResolvedColor) -> Double {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// The WCAG 2 relative luminance of an 8-bit sRGB colour.
    private static func luminance(_ color: ResolvedColor) -> Double {
        func linear(_ channel: Int) -> Double {
            let value = Double(channel) / 255
            return value <= 0.039_28 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}
