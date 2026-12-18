// ABOUTME: The search of the list of threads: which rows a query keeps, by the thread's name and its last words.
// ABOUTME: Case, accents and width are ignored the way the system's own searches ignore them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// Which threads a search of the list keeps.
///
/// ```swift
/// let shown = ThreadSearch.filter(threads, query: query, productName: brandName)
/// ```
public enum ThreadSearch {
    /// The rows of `threads` whose name or last message contains `query`, in their own order.
    /// A query of blanks keeps every row.
    ///
    /// The name is the one the row and the thread go by (``ThreadAddress/name(productName:)``, the
    /// product's for the reader's own thread) and the agent's title, so the reader's own thread is
    /// found by its specialist's title too.
    ///
    /// - Parameters:
    ///   - threads: the list's rows.
    ///   - query: what the person typed.
    ///   - productName: the product's name, which the reader's own thread goes by.
    /// - Returns: the rows that match, in the order of `threads`.
    public static func filter(
        _ threads: [ConversationSummary], query: String, productName: String
    ) -> [ConversationSummary] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else {
            return threads
        }
        return threads.filter { summary in
            let haystacks = [
                ThreadAddress(summary).name(productName: productName), summary.agentTitle,
                summary.lastMessage?.preview,
            ]
            return haystacks.contains { $0?.localizedStandardContains(needle) ?? false }
        }
    }
}
