// ABOUTME: Lays out the two-pill row through the package's public surface, in the call shape the app uses.
// ABOUTME: A row that no longer fits a phone, stops sharing one line, or loses a touch target fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import SwiftUI
import Testing

@MainActor
@Suite("Two-pill row, laid out")
struct TwoPillRowTests {
    private static let phoneWidth: CGFloat = 390
    private static let target = ComponentMetrics.minimumHitTarget

    init() throws {
        try BorealFonts.register()
    }

    /// A row built the way the draft card and the coach's decision row build theirs.
    private func row(_ first: String, _ second: String, kind: BorealPillButtonStyle.Kind) -> some View {
        TwoPillRow(.init(first, kind: kind) {}, .init(second, kind: .neutral) {})
    }

    @Test(
        "two short answers share one line, each at least a touch target",
        arguments: [BorealPillButtonStyle.Kind.filled, .tonal])
    func sideBySide(kind: BorealPillButtonStyle.Kind) throws {
        let size = try measure(row("Valider 3 × 8", "Garder 4 × 8", kind: kind), offering: Self.phoneWidth)
        #expect(size.width <= Self.phoneWidth)
        #expect(size.height >= Self.target)
        // Stacked, the row would be two targets and the gap high.
        #expect(size.height < 2 * Self.target + BorealTokens.Spacing.small)
    }

    @Test("a label longer than its half wraps inside the phone's width instead of widening the row")
    func longLabelWraps() throws {
        let short = try measure(row("Proposer", "Plus tard", kind: .filled), offering: Self.phoneWidth)
        let long = try measure(
            row(
                "Proposer à Léa Tremblay-Desrosiers les quatre séances de la semaine prochaine", "Plus tard",
                kind: .filled),
            offering: Self.phoneWidth)
        #expect(long.width <= Self.phoneWidth)
        #expect(long.height > short.height, "long \(long), short \(short)")
    }
}
