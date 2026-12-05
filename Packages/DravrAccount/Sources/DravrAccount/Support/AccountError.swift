// ABOUTME: The typed failure of an account call: the server's answer, or a request this layer did not send.
// ABOUTME: A route an account in its standing cannot use is refused here, before it can end the session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Why an account call failed.
///
/// ```swift
/// if let standing = model.checkIn.error?.standing {
///     waitingScreen(standing)        // pending or suspended, whichever path said so
/// }
/// ```
public enum AccountError: Error, Equatable, Sendable {
    /// The request was sent and failed.
    case api(APIError)
    /// The request was not sent: the route serves active accounts only, and this account is
    /// `standing`. Several routes answer such an account `401 AuthInvalid`, which the session
    /// reads as a refused credential and ends; see ``RouteAdmission``.
    case notSent(AccountStanding)

    /// The server's error, when the request was sent.
    public var apiError: APIError? {
        guard case .api(let error) = self else {
            return nil
        }
        return error
    }

    /// The account standing that stopped the call, whichever side stopped it: this layer before
    /// sending, or the server's `403 AccountPending` / `AccountSuspended`. `nil` for any other
    /// failure.
    public var standing: AccountStanding? {
        switch self {
        case .notSent(let standing):
            return standing
        case .api(let error):
            switch error.refusal {
            case .accountPending: return .pending
            case .accountSuspended: return .suspended
            default: return nil
            }
        }
    }

    /// Whether the calling task was cancelled: the screen that asked is gone, which is not a
    /// failure to show.
    var isCancellation: Bool {
        self == .api(.transport(.cancelled))
    }
}

extension APIError {
    /// The `details.reason` of a server refusal.
    var serverReason: String? {
        guard case .server(let refusal) = self else {
            return nil
        }
        return refusal.reason
    }
}
