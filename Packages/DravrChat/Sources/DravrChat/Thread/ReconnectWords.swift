// ABOUTME: The sentence of a reconnect card, cut where its button stands, and the prose beside it without that sentence or link.
// ABOUTME: Pure rules: the reply says why once, and an address a button opens is never written out as text.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The words of a reconnect card around its button.
///
/// A sentence may have the link written into it, where a surface with no control needs it. A card
/// has a button there instead, so the sentence is cut at the link.
public struct ReconnectWords: Equatable, Sendable {
    /// What is said above the button: why the connection must be made again. Empty when the
    /// reply's prose says it.
    public let before: String
    /// What is said under the button, such as what to do once reconnected. Often empty.
    public let after: String

    /// The words of `prompt`'s card.
    public init(_ prompt: ReconnectPrompt) {
        let link = prompt.url.isEmpty ? nil : prompt.text.range(of: prompt.url)
        let parts =
            link.map { (prompt.text[..<$0.lowerBound], prompt.text[$0.upperBound...]) } ?? (prompt.text[...], "")
        before = Self.removing(prompt.url, from: String(parts.0))
        after = Self.removing(prompt.url, from: String(parts.1))
    }

    /// The characters that may hold a bare address without being part of it.
    private static let wrapping = CharacterSet(charactersIn: "<>()*`.,;:!?")

    /// `text` with `address` no longer written out. A Markdown link to it stays, since it shows
    /// its own words, unless those are the address; a line that held no other words goes, its list
    /// marker with it: a marker left under a paragraph would make that paragraph a heading.
    static func removing(_ address: String, from text: String) -> String {
        let bare = address.trimmingCharacters(in: wrapping)
        guard !bare.isEmpty, text.contains(bare) else {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let written = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let lines = written.compactMap { line -> String? in
            guard line.contains(bare) else {
                return String(line)
            }
            let kept = line.split(separator: " ").filter { !writesOut(bare, in: $0) }
            guard kept.contains(where: { $0.contains(where: \.isLetter) }) else {
                return nil
            }
            return line.prefix { $0 == " " } + kept.joined(separator: " ")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether `word` is `address` written out, on its own or as the words of a Markdown link to it.
    private static func writesOut(_ address: String, in word: Substring) -> Bool {
        let wrapped = word.trimmingCharacters(in: wrapping)
        return wrapped == address || wrapped == "[\(address)](\(address)"
    }
}

extension ReconnectPrompt {
    /// The platform's sentence as it would stand in a reply's prose, link included.
    var sentence: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The same prompt for a reply whose prose already says why.
    var withoutText: ReconnectPrompt {
        ReconnectPrompt(provider: provider, displayName: displayName, url: url, text: "")
    }
}
