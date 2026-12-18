// ABOUTME: A starter an empty thread offers: a use case the server ranked for the person, its label and what a tap sends.
// ABOUTME: Mirrors StarterResponse of the server's GET /api/chat/starters, field for field.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// One starter of `GET /api/chat/starters`: something the person can do now, which the server
/// ranks from what they have connected and told it, and words as they would ask it.
///
/// The app shows the starters the server sends and never picks its own: which use case fits an
/// athlete is the server's call.
public struct ChatStarter: Decodable, Equatable, Identifiable, Sendable {
    /// The use case's catalogue id.
    public let id: String
    /// What the starter shows, in the person's language.
    public let label: String
    /// What a tap sends as the thread's first line, `uc:<slot>:<id>`: the server turns it back into
    /// the command or the question it stands for, which the thread then shows, and counts the tap.
    public let postback: String
}

/// The answer of `GET /api/chat/starters`: at most three starters, in slot order.
struct StarterList: Decodable {
    let starters: [ChatStarter]
}
