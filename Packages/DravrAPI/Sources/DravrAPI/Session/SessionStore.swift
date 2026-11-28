// ABOUTME: Reads and writes the session (access token, refresh token, user) as three Keychain items.
// ABOUTME: Pure mapping over a SecureStore; SessionManager decides when to call it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The session as it is kept on the device.
struct StoredSession: Equatable, Sendable {
    var accessToken: String
    /// `nil` only if the server ever issues a session without one; the app always asks for one.
    var refreshToken: String?
    var user: UserInfo
}

/// Persists a ``StoredSession``.
struct SessionStore: Sendable {
    let store: any SecureStore

    /// Returns the stored session, or `nil` when no complete one is stored.
    ///
    /// - Throws: ``SecureStoreError`` when the Keychain cannot be read.
    func load() throws(SecureStoreError) -> StoredSession? {
        guard let tokenData = try store.data(for: .accessToken),
            let accessToken = String(bytes: tokenData, encoding: .utf8),
            let userData = try store.data(for: .user)
        else {
            return nil
        }
        // A user record this build cannot decode is a session it cannot show; treating it as
        // absent sends the person through sign-in, which rewrites all three items.
        guard let user = try? WireCoding.makeDecoder().decode(UserInfo.self, from: userData) else {
            return nil
        }
        let refreshToken = try store.data(for: .refreshToken).flatMap { String(bytes: $0, encoding: .utf8) }
        return StoredSession(accessToken: accessToken, refreshToken: refreshToken, user: user)
    }

    /// Stores `session`. The refresh token is written first: it is single-use, so losing the
    /// successor of a token the server already retired would end the session at next launch.
    ///
    /// - Throws: ``SecureStoreError`` when the Keychain cannot be written.
    func save(_ session: StoredSession) throws(SecureStoreError) {
        if let refreshToken = session.refreshToken {
            try store.set(Data(refreshToken.utf8), for: .refreshToken)
        } else {
            try store.remove(.refreshToken)
        }
        try store.set(Data(session.accessToken.utf8), for: .accessToken)
        let userData: Data
        do {
            userData = try WireCoding.makeEncoder().encode(session.user)
        } catch {
            throw .unexpectedItem
        }
        try store.set(userData, for: .user)
    }

    /// Removes the session. Every item is attempted even when one fails.
    ///
    /// - Throws: the first ``SecureStoreError`` met.
    func clear() throws(SecureStoreError) {
        var firstFailure: SecureStoreError?
        for key in [SecureStoreKey.accessToken, .refreshToken, .user] {
            do {
                try store.remove(key)
            } catch {
                firstFailure = firstFailure ?? error
            }
        }
        if let firstFailure {
            throw firstFailure
        }
    }
}
