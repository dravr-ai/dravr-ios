// ABOUTME: Lays out the start of an empty thread: it fits a phone at every size, and its starters stack when the text is large.
// ABOUTME: Without starters it draws neither them nor their line.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("The start of an empty thread, laid out")
struct ThreadStartTests {
    private static let phoneWidth: CGFloat = 390
    private static let phoneHeight: CGFloat = 844

    init() throws {
        try BorealFonts.register()
    }

    private func start(starters labels: [String]) -> ThreadStart {
        ThreadStart(
            title: "Ask Dravr about your training", message: "Dravr reads your training and answers here.",
            startersTitle: "Or start here",
            starters: labels.enumerated().map { index, label in
                ReplyChoices.Choice(id: index, label: label, opensLink: false) {}
            })
    }

    @Test(
        "the start fits a phone's width at every size",
        arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility3, .accessibility5])
    func fitsTheWidth(size: DynamicTypeSize) throws {
        let measured = try measure(
            start(starters: ["Finish my profile", "Connect my watch", "Fuel a long ride"]).dynamicTypeSize(size),
            offering: Self.phoneWidth, height: Self.phoneHeight)
        #expect(measured.width <= Self.phoneWidth, "\(size)")
    }

    @Test("the starters and their line take room only when the server offers some")
    func startersTakeRoomOnlyWhenOffered() throws {
        let offered = try measure(
            ReplyChoices(
                title: "Or start here", choices: [.init(id: 0, label: "Finish my profile", opensLink: false) {}]),
            width: Self.phoneWidth)
        let none = try measure(start(starters: []).scrollDisabled(true), width: Self.phoneWidth)
        let some = try measure(start(starters: ["Finish my profile"]).scrollDisabled(true), width: Self.phoneWidth)
        #expect(some.height >= none.height + offered.height)
    }
}
