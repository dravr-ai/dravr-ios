// ABOUTME: The authentication state the app renders: restoring, signed out with a reason, or signed in.
// ABOUTME: A signed-in account also has a standing, because a pending, suspended or legally blocked account keeps its session.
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
    /// The server refused to renew the session because this account is not permitted the app's
    /// grant (`access_denied`, reason `permission_denied`), a refusal with no standing to wait out.
    case accessDenied
    /// The person deleted their account on this device. The server erased it and ended every
    /// session; `receipt` is the deletion's record, shown once for the person to quote.
    case accountDeleted(DeletionReceipt)
    /// The Keychain could not be read, so a stored session, if any, is out of reach for this
    /// launch. Nothing was deleted.
    case storageUnavailable
}

/// Whether a signed-in account may use the product.
///
/// A 403 never signs anyone out. `AccountPending`, `AccountSuspended` and
/// `LegalAcceptanceRequired` change the standing instead, and the app shows the waiting, the
/// suspended or the accept screen over a session that is kept.
public enum AccountStanding: Equatable, Sendable {
    /// In good standing.
    case active
    /// Waiting for email confirmation or an admin's review: every API call answers 403.
    case pending
    /// Suspended.
    case suspended
    /// Refused until the account accepts the current Terms and Privacy Policy: every call answers
    /// `403 LegalAcceptanceRequired`. The requirement is what the accept screen shows; `nil` when
    /// neither the refusal nor the stored user said what it is, and reading the session learns it.
    case legalAcceptanceRequired(LegalRequirement?)

    /// The standing `user` says it has: its status first, then whether its legal status refuses it.
    init(_ user: UserInfo) {
        switch user.userStatus {
        case .pending:
            self = .pending
        case .suspended:
            self = .suspended
        default:
            if let legal = user.legal, legal.isBlocking {
                self = .legalAcceptanceRequired(legal.required)
            } else {
                self = .active
            }
        }
    }

    /// The standing after the session adopted `user`, which was `previous`.
    ///
    /// A user read from a server that does not send `legal` says nothing about it, so a legal
    /// refusal met earlier stands until a read says the account settled it.
    init(adopting user: UserInfo, previous: Self) {
        let read = Self(user)
        if read == .active, user.legal == nil, case .legalAcceptanceRequired = previous {
            self = previous
        } else {
            self = read
        }
    }

    /// The standing a refusal says the account has, when it says one: a 403 of a call, or a
    /// refresh refused with `access_denied` naming a suspended or pending account. `user` supplies
    /// the requirement when a legal refusal does not carry it.
    public init?(refusal error: APIError, user: UserInfo?) {
        switch error {
        case .server(let server):
            switch server.refusal {
            case .accountPending:
                self = .pending
            case .accountSuspended:
                self = .suspended
            case .legalAcceptanceRequired:
                self = .legalAcceptanceRequired(server.legalRequirement ?? user?.legal?.required)
            default:
                return nil
            }
        case .oauth(let token) where token.code == .accessDenied:
            switch token.reason {
            case .accountPending?:
                self = .pending
            case .accountSuspended?:
                self = .suspended
            default:
                return nil
            }
        default:
            return nil
        }
    }
}
