// ABOUTME: Proves the generated tokens are usable: every colour resolves from the bundle's catalog in both appearances.
// ABOUTME: A few values are pinned against the design system so a catalog that compiles to the wrong colours fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@Suite("Boreal tokens")
struct BorealTokensTests {
    @Test("the generated file lists colour tokens, each once")
    func assetNamesAreListedOnce() {
        let names = BorealTokens.Colors.assetNames
        #expect(names.count >= 60)
        #expect(Set(names).count == names.count)
    }

    @Test("every colour token resolves from the bundle", arguments: BorealTokens.Colors.assetNames)
    func everyColourResolves(name: String) throws {
        let light = try #require(ResolvedColor.named(name, dark: false), "\(name) has no light value in the bundle")
        let dark = try #require(ResolvedColor.named(name, dark: true), "\(name) has no dark value in the bundle")
        #expect(light.alphaThousandths > 0)
        #expect(dark.alphaThousandths > 0)
    }

    @Test("a name the catalog does not hold does not resolve")
    func unknownNameDoesNotResolve() {
        #expect(ResolvedColor.named("notABorealToken", dark: false) == nil)
    }

    @Test("the primary is forest in light and mint in dark")
    func primaryFollowsTheAppearance() {
        #expect(
            ResolvedColor.named("primary", dark: false)
                == ResolvedColor(red: 0x25, green: 0x5F, blue: 0x4D, alphaThousandths: 1000))
        #expect(
            ResolvedColor.named("primary", dark: true)
                == ResolvedColor(red: 0xA3, green: 0xD0, blue: 0xBE, alphaThousandths: 1000))
    }

    @Test("a hairline keeps its ink and its alpha in each appearance")
    func hairlinesKeepTheirAlpha() {
        #expect(
            ResolvedColor.named("ghostBorder", dark: false)
                == ResolvedColor(red: 0x9B, green: 0xA5, blue: 0x9F, alphaThousandths: 400))
        #expect(
            ResolvedColor.named("ghostBorder", dark: true)
                == ResolvedColor(red: 0xC0, green: 0xC8, blue: 0xC3, alphaThousandths: 220))
        #expect(ResolvedColor.named("ghostBorderFaint", dark: false)?.alphaThousandths == 260)
        #expect(ResolvedColor.named("ghostBorderStrong", dark: true)?.alphaThousandths == 340)
    }

    @Test("pillars, feedback hues and bound inks are in the catalog under their token names")
    func groupsArePresent() {
        let names = Set(BorealTokens.Colors.assetNames)
        let expected = [
            "activity", "nutrition", "recovery", "mobility", "success", "warning", "info", "error",
            "onActivityContainer", "onWarningContainer", "markInk", "surfaceContainerLowest", "scrim",
        ]
        #expect(expected.allSatisfy(names.contains))
        #expect(
            ResolvedColor.named("onRecoveryContainer", dark: true)
                == ResolvedColor(red: 0xA9, green: 0xC0, blue: 0xC6, alphaThousandths: 1000))
    }

    @Test("a SwiftUI accessor resolves to its colour set in the environment's scheme")
    func swiftUIAccessorsFollowTheScheme() {
        var environment = EnvironmentValues()
        environment.colorScheme = .dark
        let dark = BorealTokens.Colors.surface.resolve(in: environment)
        environment.colorScheme = .light
        let light = BorealTokens.Colors.surface.resolve(in: environment)
        #expect(light != dark)
        #expect(light.opacity == 1)
    }

    @Test("the scales carry the design system's steps")
    func scalesCarryTheirSteps() {
        #expect(BorealTokens.Spacing.extraSmall == 4)
        #expect(BorealTokens.Spacing.medium == 16)
        // The companion's in-between steps.
        #expect(BorealTokens.Spacing.xsPlus == 6)
        #expect(BorealTokens.Spacing.smPlus == 10)
        #expect(BorealTokens.Spacing.smMd == 12)
        #expect(BorealTokens.Spacing.mdMinus == 14)
        #expect(BorealTokens.Radius.extraExtraLarge == 16)
        #expect(BorealTokens.Spacing.extraExtraLarge == 48)
        #expect(BorealTokens.Radius.small == 2)
        #expect(BorealTokens.Radius.extraLarge == 12)
        #expect(BorealTokens.Weight.semibold == .semibold)
        #expect(BorealTokens.Typography.brandTrackingEm == 0.15)
    }
}
