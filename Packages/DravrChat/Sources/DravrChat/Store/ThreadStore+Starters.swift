// ABOUTME: The starters an empty thread of the person's own offers, read from the server when that thread is shown.
// ABOUTME: A tap on one is a send of its postback under its label, as a reply's chip is.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

extension ThreadStore {
    /// Reads the starters the server offers an empty thread into ``starters``.
    ///
    /// The view calls it each time it shows the person's own thread empty: the server counts each
    /// read as one showing. A tap sends the starter's postback under its label,
    /// `send(starter.postback, display: starter.label, origin: .chip)`.
    public func loadStarters() async {
        do {
            starters = try await service.starters()
        } catch {
            // Starters only shorten a first message the composer can write anyway: a read that
            // failed leaves none, and the empty thread still says what to do.
            starters = []
        }
    }
}
