// ABOUTME: Pins the type rules: every role is a system text style, and only two roles reach below the 12 pt floor.
// ABOUTME: Sizes are the platform's and are measured where they are drawn, in BorealTypeRenderTests.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@Suite("Boreal text styles")
struct BorealTextStyleTests {
    @Test("Caption 2 is reachable only through the bubble timestamp and the watch legend")
    func captionTwoHasTwoRoles() {
        let roles = BorealTextStyle.allCases.filter { $0.textStyle == .caption2 }
        #expect(roles == [.bubbleTimestamp, .watchLegend])
    }

    @Test("every other role has a text style of its own, none below Caption")
    func otherRolesRespectTheFloor() {
        let styles = BorealTextStyle.allCases.map(\.textStyle).filter { $0 != .caption2 }
        #expect(
            styles == [
                .largeTitle, .title, .title2, .title3, .headline, .body, .callout, .subheadline, .footnote, .caption,
            ]
        )
    }

    @Test("a role's font is the system font of its text style")
    func rolesAreSystemTextStyles() {
        #expect(BorealTextStyle.body.font == Font.system(.body))
        #expect(BorealTextStyle.bubbleTimestamp.font == Font.system(.caption2))
    }

    @Test("a compared number weight selects its JetBrains Mono face")
    func numberWeightsSelectMonoFaces() {
        #expect(BorealNumberWeight.regular.face == .monoRegular)
        #expect(BorealNumberWeight.medium.face == .monoMedium)
    }

    @Test("the onboarding headline is 26 on 32")
    func onboardingHeadlineMetrics() {
        #expect(BorealBrandType.onboardingHeadlinePointSize == 26)
        #expect(BorealBrandType.onboardingHeadlineLineHeight == 32)
    }
}
