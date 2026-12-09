// ABOUTME: The session's refresh: one exchange of the refresh token in flight, shared by every request that needs it.
// ABOUTME: A refused grant ends the session, as expired or as suspended; any other failure keeps it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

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
                // The server spends the presented token before it checks the account, so a
                // suspended account is left with no token to try again with.
                endSession(.accountSuspended)
                return .signedOut
            default:
                return .failed(error)
            }
        }
    }
}
