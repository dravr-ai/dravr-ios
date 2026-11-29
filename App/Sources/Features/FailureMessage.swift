// ABOUTME: The sentence a person reads when a read of the server fails: offline when nothing answered, else unavailable.
// ABOUTME: One wording for every screen that shows a failed read, so a waiting screen and a stale list say the same thing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrStrings
import Foundation

extension APIError {
    /// What a person reads about this failure. A request that reached no server is the device
    /// being offline; any answer the server refused or garbled is the service being unavailable,
    /// since nothing the person typed can change it.
    var failureMessage: LocalizedStringResource {
        if case .transport = self {
            return L10n.Errors.offline
        }
        return L10n.Errors.generic
    }
}
