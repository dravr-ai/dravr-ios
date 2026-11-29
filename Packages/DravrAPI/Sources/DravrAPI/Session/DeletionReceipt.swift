// ABOUTME: The hash-chained record the server keeps of an account deletion, for the person to quote.
// ABOUTME: Lives with the session because the signed-out state of a deleted account carries it to the screen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The receipt of a deletion (`POST /api/user/account-deletion`, dravr-platform
/// `crates/pierre-routes-auth/src/account_deletion.rs`).
public struct DeletionReceipt: Decodable, Equatable, Sendable {
    /// The receipt's id, the one the person quotes.
    public let id: String
    /// Its position in the server's deletion ledger.
    public let seq: Int64
    /// Its chained hash.
    public let hash: String

    /// Creates a receipt from its parts, as the server issued them.
    public init(id: String, seq: Int64, hash: String) {
        self.id = id
        self.seq = seq
        self.hash = hash
    }
}
