// ABOUTME: The authentication state the app renders: restoring, signed out with a reason, or signed in.
// ABOUTME: A signed-in account also has a standing, because a pending or suspended account keeps its session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Whether someone is signed in, as the session knows it.
public enum AuthState: Equatable, Sendable {
    /// The stored session has not been read yet. Shown as the launch screen, never as signed out.
    case restoring
    /// Nobody is signed in. `reason` is `nil` when nobody ever was on this install.
    case signedOut(SignOutReason?)
    /// Someone is signed in. Check `standing` before showing the product.
    case signedIn(UserInfo, standing: AccountStanding)

    /// The signed-in user, if any.
    public var user: UserInfo? {
        guard case .signedIn(let user, _) = self else {
            return nil
        }
        return user
    }
}

/// Why a session ended.
public enum SignOutReason: Equatable, Sendable {
    /// The person signed out.
    case userInitiated
    /// The server no longer accepts the session: the refresh token expired, was revoked or was
    /// replayed, or a renewed token was refused again.
    case sessionExpired
    /// The server refused to renew the session because the account is suspended.
    case accountSuspended
    /// The person deleted their account on this device. The server erased it and ended every
    /// session; `receipt` is the deletion's record, shown once for the person to quote.
    case accountDeleted(DeletionReceipt)
    /// The Keychain could not be read, so a stored session, if any, is out of reach for this
    /// launch. Nothing was deleted.
    case storageUnavailable
}

/// Whether a signed-in account may use the product.
///
/// A 403 never signs anyone out. `AccountPending` and `AccountSuspended` change the standing
/// instead, and the app shows the waiting or the suspended screen over a session that is kept.
public enum AccountStanding: Equatable, Sendable {
    /// In good standing.
    case active
    /// Waiting for email confirmation or an admin's review: every API call answers 403.
    case pending
    /// Suspended.
    case suspended

    init(_ status: UserStatus) {
        self =
            switch status {
            case .pending: .pending
            case .suspended: .suspended
            default: .active
            }
    }
}
