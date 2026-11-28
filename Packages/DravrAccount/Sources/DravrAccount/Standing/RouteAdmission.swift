// ABOUTME: Which account standings a server route may be called in, so a waiting account never ends its own session.
// ABOUTME: Routes behind the server's AuthenticatedUser extractor answer a pending or suspended account 401.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The standings a route serves.
///
/// The server refuses an account that is not active in two ways, depending on how a route
/// authenticates:
///
/// - routes that read the session themselves (`/api/auth/session`, `/api/providers` and the
///   provider routes, the `/api/user/*` settings and account-deletion routes this package calls)
///   answer `403 AccountPending` or `AccountSuspended`. The session keeps going and records the
///   standing;
/// - routes behind the `AuthenticatedUser` extractor (`/api/chat/*`, `/api/me/*`,
///   `/api/notifications*`, `/api/groups/*`, `/api/coach/*`, `/api/commands`,
///   `/api/users/me/*`) fold the refusal into `401 AuthInvalid`
///   (`crates/pierre-middleware/src/extractors.rs`, `extract_auth_from_headers`). `SessionManager`
///   reads a 401 as a lapsed token, refreshes, is refused again and ends the session.
///
/// So a route of the second kind is ``activeOnly``: it is not called while the session's standing
/// is pending or suspended, and the caller gets ``AccountError/notSent(_:)``. The standing is the
/// one the session holds, which the launch's session check sets (`SessionModel.run()` restores
/// before any screen loads); a call made before that check finds no standing and is sent. A
/// screen gates on the same answer before it offers the action:
///
/// ```swift
/// if case .signedIn(_, let standing) = sessionModel.state, RouteAdmission.activeOnly.admits(standing) {
///     ChatList()
/// } else {
///     WaitingForActivation()
/// }
/// ```
public enum RouteAdmission: Equatable, Sendable {
    /// The route answers every signed-in account, with a 403 at worst.
    case anyStanding
    /// The route serves active accounts only, and answers any other a 401.
    case activeOnly

    /// Whether an account in `standing` may call a route of this kind.
    public func admits(_ standing: AccountStanding) -> Bool {
        switch self {
        case .anyStanding: true
        case .activeOnly: standing == .active
        }
    }
}
