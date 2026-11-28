// ABOUTME: Transcript pages of any length for the room-paging tests, each entry a captured entry with its own id and time.
// ABOUTME: The capture holds four entries; the paging rule needs full 200-entry pages, so the captured shape is repeated.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// Builds transcript bodies from the captured coach transcript.
enum TranscriptPages {
    /// The instant entry 0 was recorded at; entry `n` is `n` seconds later.
    private static let origin = "2026-11-28T08:00:00Z"

    struct Unreadable: Error {}

    /// When entry `index` was recorded.
    static func instant(of index: Int) throws -> Date {
        try DravrChatTests.instant(origin).addingTimeInterval(TimeInterval(index))
    }

    /// A body of `count` entries, oldest first, numbered from `start`: each is the capture's
    /// first entry with the id `entry-<n>` and its own instant.
    static func page(count: Int, startingAt start: Int) throws -> Data {
        guard
            var body = try JSONSerialization.jsonObject(with: Fixture.coachTranscript.data()) as? [String: Any],
            let template = (body["entries"] as? [[String: Any]])?.first
        else {
            throw Unreadable()
        }
        body["entries"] = try (start..<(start + count)).map { index in
            var entry = template
            entry["id"] = "entry-\(index)"
            entry["created_at"] = try instant(of: index).formatted(.iso8601)
            return entry
        }
        return try JSONSerialization.data(withJSONObject: body)
    }
}
