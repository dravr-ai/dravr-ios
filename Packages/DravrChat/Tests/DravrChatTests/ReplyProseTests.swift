// ABOUTME: The agent's Markdown laid out for one Text: headings, lists and paragraphs each on their own lines.
// ABOUTME: Checks the characters drawn and the weight a heading takes, and that unparsable text comes back as written.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import DravrChat

@Suite("The agent's Markdown is laid out on lines")
struct ReplyProseTests {
    private func characters(_ markdown: String) -> String {
        String(ReplyProse.attributed(markdown).characters)
    }

    @Test("paragraphs keep a blank line between them, and a single line break reads as a space, as on the web")
    func paragraphs() {
        #expect(characters("Rest today.\n\nRun tomorrow.") == "Rest today.\n\nRun tomorrow.")
        #expect(characters("Rest today.\nRun tomorrow.") == "Rest today. Run tomorrow.")
    }

    @Test("a heading loses its hashes and is drawn in the strong weight")
    func heading() throws {
        let text = ReplyProse.attributed("## Your week\n\nIt was steady.")
        #expect(String(text.characters) == "Your week\n\nIt was steady.")
        let heading = try #require(text.runs.first)
        #expect(String(text[heading.range].characters) == "Your week")
        #expect(heading.inlinePresentationIntent?.contains(.stronglyEmphasized) == true)
        let body = try #require(text.runs.last)
        #expect(body.inlinePresentationIntent?.contains(.stronglyEmphasized) != true)
    }

    @Test("list items sit one per line after their bullet or number, nested ones indented")
    func lists() {
        #expect(characters("- one\n- two") == "• one\n• two")
        #expect(characters("1. Rest Monday\n2. Run Tuesday\n   - easy") == "1. Rest Monday\n2. Run Tuesday\n    • easy")
        #expect(characters("Plan:\n\n- one\n\nAfter.") == "Plan:\n\n• one\n\nAfter.")
    }

    @Test("a second paragraph of one item is indented under it, with no second marker")
    func itemParagraphs() {
        #expect(characters("- first\n\n  more\n- second") == "• first\n    more\n• second")
    }

    @Test("inline emphasis and links survive the layout")
    func inline() throws {
        let text = ReplyProse.attributed("It was **steady**, see [the plan](https://app.dravr.ai/plan).")
        #expect(String(text.characters) == "It was steady, see the plan.")
        #expect(text.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
        #expect(text.runs.contains { $0.link == URL(string: "https://app.dravr.ai/plan") })
        #expect(text.runs.allSatisfy { $0.presentationIntent == nil })
    }

    @Test("a code block keeps its lines without the fence's trailing break")
    func codeBlock() {
        #expect(characters("Splits:\n\n```\n5:00\n4:55\n```") == "Splits:\n\n5:00\n4:55")
    }

    @Test("empty text stays empty")
    func empty() {
        #expect(characters("").isEmpty)
    }
}
