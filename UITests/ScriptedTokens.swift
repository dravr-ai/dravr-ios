// ABOUTME: The scripted server's token lifetime: an access token that lapses, and a refresh refused with access_denied.
// ABOUTME: A test steers it mid-run; the athlete's token route asks it whether a refresh goes through.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// The token lifetime of the scripted athlete's session, which a test steers while the app runs.
///
/// A lapsed access token is refused (401) until a refresh goes through. A refresh refusal is the
/// token endpoint's `access_denied` naming the account's state as `reason`
/// (`crates/pierre-routes-auth/src/token_errors.rs`, `grant_error_response`), or naming none.
final class ScriptedTokens: Sendable {
    private struct State {
        var accessLapsed = false
        var refusal: Data?
    }

    private let state = Mutex(State())

    /// Whether the access token lapsed: refused until a refresh issues the next one.
    var accessLapsed: Bool {
        state.withLock { $0.accessLapsed }
    }

    /// The refusal every refresh meets now, `nil` when refreshes go through.
    var refusal: Data? {
        state.withLock { $0.refusal }
    }

    // MARK: - Steering

    /// Lets the access token lapse: every API call answers 401 until a refresh renews it.
    func lapseAccessToken() {
        state.withLock { $0.accessLapsed = true }
    }

    /// Denies the account the refresh grant (`access_denied`, reason `permission_denied`).
    func denyGrant() {
        refuseRefresh(reason: "permission_denied")
    }

    /// Refuses every refresh with `access_denied` naming `reason`, or no reason when `nil`, until
    /// ``allowRefresh()`` or a new sign-in.
    func refuseRefresh(reason: String?) {
        state.withLock { $0.refusal = Self.accessDenied(reason: reason) }
    }

    /// Lets refreshes through again.
    func allowRefresh() {
        state.withLock { $0.refusal = nil }
    }

    // MARK: - Serving

    /// A refresh went through: the access token it issues is accepted.
    func renewed() {
        state.withLock { $0.accessLapsed = false }
    }

    /// A new sign-in is a new session, whatever became of the tokens before.
    func signedIn() {
        state.withLock { $0 = State() }
    }

    /// The token endpoint's refusal of an account, naming its state as `reason`; with no reason,
    /// the bare refusal a server older than the `reason` member sends.
    static func accessDenied(reason: String?) -> Data {
        guard let reason else {
            return Data(#"{"error":"access_denied","error_description":"Account refused"}"#.utf8)
        }
        return Data(#"{"error":"access_denied","error_description":"Account refused","reason":"\#(reason)"}"#.utf8)
    }
}
