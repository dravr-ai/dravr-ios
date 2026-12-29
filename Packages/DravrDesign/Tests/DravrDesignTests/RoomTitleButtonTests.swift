// ABOUTME: Tests that the title that is one button takes the room title's place without moving it, and stays tappable.
// ABOUTME: At the largest text sizes its wrapped line takes less height than the plain title's, to clear the status bar.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Room title button")
struct RoomTitleButtonTests {
    private static let name = "Dravr"
    private static let lead = "Ultra-Trail Agent"
    private static let longLead = "Norwegian Double Threshold Agent"

    @Test("with a line that fits, active or not, the button is the size of the title it replaces")
    func sameSizeAsTheTitle() throws {
        let title = try measure(
            RoomTitle(name: Self.name, subtitle: Self.lead, avatar: .mark).environment(\.dynamicTypeSize, .large),
            width: 280)
        for isActive in [true, false] {
            let button = try measure(
                Self.button(Self.lead, isActive: isActive).environment(\.dynamicTypeSize, .large), width: 280)
            #expect(button == title, "active: \(isActive)")
        }
        #expect(title.height >= ComponentMetrics.minimumHitTarget)
    }

    #if os(iOS)
        @Test("a line that wraps at the largest text size costs the button less height than the title")
        func wrappedLineIsTighter() throws {
            let title = try measure(
                RoomTitle(name: Self.name, subtitle: Self.longLead, avatar: .mark)
                    .environment(\.dynamicTypeSize, .accessibility5), width: 300)
            let wrapped = try measure(
                Self.button(Self.longLead).environment(\.dynamicTypeSize, .accessibility5), width: 300)
            let short = try measure(
                Self.button("Agent").environment(\.dynamicTypeSize, .accessibility5), width: 300)
            #expect(wrapped.height < title.height)
            #expect(wrapped.height > short.height, "The long line did not wrap.")
        }
    #endif

    private static func button(_ line: String, isActive: Bool = true) -> RoomTitleButton {
        RoomTitleButton(name: name, subtitle: line, avatar: .mark, hint: "Change agent", isActive: isActive) {}
    }
}
