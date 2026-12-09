// ABOUTME: The session's refresh: one exchange of the refresh token in flight, shared by every request that needs it.
// ABOUTME: A dead grant or a denied permission ends the session; a suspended or pending account keeps it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import OSLog

extension SessionManager {
    /// The outcome of the one refresh in flight, started when none is.
    func refreshOnce() async -> RefreshOutcome {
        if let refreshTask {
            return await refreshTask.value
        }
        let task = Task { await self.performRefresh() }
        refreshTask = task
        return await task.value
    }

    private func performRefresh() async -> RefreshOutcome {
        defer { refreshTask = nil }
        guard let current = session else {
            return .signedOut
        }
        guard let refreshToken = current.refreshToken else {
            endSession(.sessionExpired)
            return .signedOut
        }
        let startedEpoch = epoch
        do {
            let response = try await endpoints.refresh(refreshToken: refreshToken)
            guard startedEpoch == epoch else {
                return .signedOut
            }
            adopt(
                StoredSession(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken ?? refreshToken,
                    user: response.user ?? current.user),
                readUser: response.user != nil)
            return .refreshed(accessToken: response.accessToken)
        } catch {
            guard startedEpoch == epoch else {
                return .signedOut
            }
            guard case .oauth(let refusal) = error, refusal.status == HTTPStatus.badRequest else {
                return .failed(error)
            }
            switch refusal.code {
            case .invalidGrant:
                endSession(.sessionExpired)
                return .signedOut
            case .accessDenied:
                return await denied(refusal, error: error)
            default:
                return .failed(error)
            }
        }
    }

    /// What a refresh refused with `access_denied` does to the session, by the reason it names.
    ///
    /// The server keeps the presented refresh token when it refuses a suspended or pending
    /// account, so the session stays stored and the same token exchanges again once the account
    /// is active: the standing shows the suspension or the wait meanwhile. An account not
    /// permitted the grant (`permission_denied`) has no standing to wait out, so that one signs
    /// out. The server refuses an account before it exchanges the presented token, so that token
    /// may still be live: the sign-out asks the server to revoke it, as any sign-out does.
    /// A reason this build does not know, or none, keeps the session: the refresh fails and the
    /// next one asks again.
    private func denied(_ refusal: OAuthError, error: APIError) async -> RefreshOutcome {
        if let refused = AccountStanding(refusal: error, user: session?.user) {
            setStanding(refused)
        } else if refusal.reason == .permissionDenied {
            await signOut(reason: .accessDenied)
            return .signedOut
        } else {
            // The reason is the server's text, so it stays private; whether there was one is not.
            let named = refusal.reason == nil ? "none" : "unknown"
            let raw = refusal.reason?.rawValue ?? ""
            Log.logger(.session).notice(
                "refresh refused (access_denied, reason \(named, privacy: .public) \(raw)); keeping the session")
        }
        return .failed(error)
    }
}
