// ABOUTME: The state of a write a model sends: in flight, or refused with a typed error.
// ABOUTME: One write at a time per model, so a second tap while the first is in flight sends nothing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// What a model knows about the write it last sent.
public struct SaveState: Equatable, Sendable {
    /// Whether a write is in flight, to disable the control that started it.
    public private(set) var isSaving = false
    /// Why the last write failed; cleared when the next one starts.
    public private(set) var error: AccountError?

    /// Creates the state of a model that has written nothing.
    public init() {}

    /// Starts a write. Returns `false`, and changes nothing, while another one is in flight.
    mutating func begin() -> Bool {
        guard !isSaving else {
            return false
        }
        isSaving = true
        error = nil
        return true
    }

    mutating func succeed() {
        isSaving = false
    }

    /// Forgets why the last write failed, once what it would have changed is read again.
    mutating func forgetFailure() {
        error = nil
    }

    /// Records a failed write. A cancelled request is not a failure.
    mutating func fail(_ failure: AccountError) {
        isSaving = false
        if !failure.isCancellation {
            error = failure
        }
    }
}
