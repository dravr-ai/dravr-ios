// ABOUTME: Lays the agent's Markdown out as text a single SwiftUI Text can draw: headings, lists and paragraphs on lines.
// ABOUTME: Parses the full syntax, as the web does, then writes each block on its own line with its marker and weight.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The agent's Markdown as attributed text.
///
/// The server writes replies in Markdown. Parsed with the full syntax, an `AttributedString`
/// keeps each block only as a presentation intent, which `Text` ignores: the paragraphs would
/// run together and a list would lose its markers. Parsing inline-only instead leaves the block
/// syntax (`## `, `1. `) on screen as typed. So the reply is parsed in full, as the web's Markdown
/// renderer reads it (a single line break is a space), and each block is written on a line of
/// its own: a heading in the strong weight, a list item after its bullet or number, indented by
/// its depth.
///
/// ```swift
/// Text(ReplyProse.attributed(ReplyLayout.prose(message.content, beside: cards)))
/// ```
public enum ReplyProse {
    /// The marker written before an item of an unordered list.
    static let bullet = "•"
    /// The indent of each list level below the first.
    static let nestedIndent = "    "
    /// What separates two blocks: a blank line, as between paragraphs.
    static let blockSeparator = "\n\n"
    /// What separates two items of a list: one line break.
    static let itemSeparator = "\n"

    /// The reply laid out for `Text`. Text that does not parse as Markdown is the reply all the
    /// same, so it comes back as it was written.
    public static func attributed(_ markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let parsed = try? AttributedString(markdown: markdown, options: options) else {
            return AttributedString(markdown)
        }
        var laidOut = AttributedString()
        var previous: Block?
        for (intent, range) in parsed.runs[\.presentationIntent] {
            let block = Block(intent)
            if let previous {
                laidOut += AttributedString(
                    previous.isListItem && block.isListItem ? itemSeparator : blockSeparator)
            }
            let startsItem = block.item.map { $0.identity != previous?.item?.identity } ?? false
            laidOut += AttributedString(block.prefix(startsItem: startsItem))
            laidOut += block.text(parsed[range])
            previous = block
        }
        return laidOut
    }
}

/// One block of a parsed reply: what it is, read from its presentation intent, innermost first.
private struct Block {
    /// The list item a block sits in: which one, its number, and whether its list is ordered.
    struct Item {
        let identity: Int
        let ordinal: Int
        let isOrdered: Bool
    }

    /// The innermost list item holding the block, if it is in a list.
    let item: Item?
    /// How many lists the block is nested in.
    let depth: Int
    /// Whether the block is a heading.
    let isHeader: Bool
    /// Whether the block is a code block, whose text ends with the fence's line break.
    let isCode: Bool

    init(_ intent: PresentationIntent?) {
        let components = intent?.components ?? []
        var item: Item?
        var depth = 0
        var isHeader = false
        var isCode = false
        for (index, component) in components.enumerated() {
            switch component.kind {
            case .listItem(let ordinal):
                depth += 1
                if item == nil {
                    let list = components.dropFirst(index + 1).first?.kind
                    item = Item(identity: component.identity, ordinal: ordinal, isOrdered: list == .orderedList)
                }
            case .header:
                isHeader = true
            case .codeBlock:
                isCode = true
            default:
                break
            }
        }
        self.item = item
        self.depth = depth
        self.isHeader = isHeader
        self.isCode = isCode
    }

    var isListItem: Bool {
        item != nil
    }

    /// The indent and, on the item's first block, the marker written before the block.
    func prefix(startsItem: Bool) -> String {
        guard let item else {
            return ""
        }
        let indent = String(repeating: ReplyProse.nestedIndent, count: max(depth - 1, 0))
        guard startsItem else {
            return indent + ReplyProse.nestedIndent
        }
        let marker = item.isOrdered ? "\(item.ordinal)." : ReplyProse.bullet
        return indent + marker + " "
    }

    /// The block's own text, without its block intent, a heading in the strong weight.
    func text(_ slice: AttributedSubstring) -> AttributedString {
        var text = AttributedString(slice)
        text.presentationIntent = nil
        if isCode, text.characters.last == "\n" {
            text.characters.removeLast()
        }
        if isHeader {
            for run in text.runs {
                let inline = run.inlinePresentationIntent ?? []
                text[run.range].inlinePresentationIntent = inline.union(.stronglyEmphasized)
            }
        }
        return text
    }
}
