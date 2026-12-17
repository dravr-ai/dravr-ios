// ABOUTME: Tests the page control: where its pill lies as the pages move, and that its labels keep their touch targets.
// ABOUTME: The pill must rest on one label at each end, cover both halfway, and never leave them on an overscroll.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Pages control")
struct PagesControlTests {
    private static let labels = [
        CGRect(x: 0, y: 0, width: 110, height: 44), CGRect(x: 110, y: 0, width: 70, height: 44),
    ]

    init() throws {
        try BorealFonts.register()
    }

    @Test("the pill rests on the label of the page on screen", arguments: [0, 1])
    func rests(page: Int) throws {
        #expect(try #require(PagePill.span(over: Self.labels, at: CGFloat(page))) == Self.labels[page])
    }

    @Test("halfway, the pill covers both labels")
    func stretches() throws {
        let span = try #require(PagePill.span(over: Self.labels, at: 0.5))
        #expect(span == Self.labels[0].union(Self.labels[1]))
    }

    @Test("the far edge leads over the first half of the way, the near edge follows over the second")
    func edges() throws {
        let early = try #require(PagePill.span(over: Self.labels, at: 0.25))
        #expect(early.minX == Self.labels[0].minX)
        #expect(early.maxX == (Self.labels[0].maxX + Self.labels[1].maxX) / 2)
        let late = try #require(PagePill.span(over: Self.labels, at: 0.75))
        #expect(late.minX == (Self.labels[0].minX + Self.labels[1].minX) / 2)
        #expect(late.maxX == Self.labels[1].maxX)
    }

    @Test("a page pulled past either end leaves the pill on the label there", arguments: [(-0.3, 0), (1.4, 1)])
    func overscroll(position: CGFloat, page: Int) throws {
        #expect(try #require(PagePill.span(over: Self.labels, at: position)) == Self.labels[page])
    }

    @Test("no pill is drawn before the labels are laid out")
    func unlaid() {
        #expect(PagePill.span(over: [], at: 0) == nil)
    }

    @Test("each label is a touch target, and a mark widens its own label alone")
    func targets() throws {
        func control(mark: String?) -> some View {
            PagesControl(
                [.init(0, title: "Athlètes", mark: mark), .init(1, title: "Moi")], selection: 0, position: 0
            ) { _ in }
        }
        let plain = try measure(control(mark: nil), offering: 390)
        let marked = try measure(control(mark: "Quelque chose t'attend"), offering: 390)
        #expect(plain.height >= ComponentMetrics.minimumHitTarget)
        #expect(plain.width >= 2 * ComponentMetrics.minimumHitTarget)
        #expect(marked.width == plain.width + ComponentMetrics.statusDot + BorealTokens.Spacing.xsPlus)
        #expect(marked.height == plain.height)
    }
}
