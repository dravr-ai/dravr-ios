// ABOUTME: Why a message did not get its reply: refused before the turn, failed during it, or its stream was lost.
// ABOUTME: Says whether sending the same message again may succeed; the app words the failure from the cause.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Why a turn failed.
public enum TurnFailureReason: Equatable, Sendable {
    /// The server refused the request before the turn began, or the request never reached it.
    case refused(APIError)
    /// The turn began and ended on a `failed` frame.
    case failed(TurnFailure)
    /// The stream ended without a terminal event.
    case stream(TurnStreamError)

    /// The server codes a turn fails with that a moment later may not: an upstream outage, a
    /// shed request, a throttled provider. Every other code (a quota, a refused permission, a
    /// malformed question) answers the same question the same way however often it is asked.
    private static let transientCodes: Set<ServerErrorCode> = [
        .resourceUnavailable,
        .externalServiceUnavailable,
        .externalServiceError,
        .externalRateLimited,
        .rateLimitExceeded,
    ]

    private static let serviceUnavailableStatus = 503

    /// Whether the failure is of a kind that sending the same message again may get past.
    ///
    /// True for a transient server code, an uncoded 503, a request that never reached the
    /// server or timed out on the way, and a connection that broke mid-stream. False for a
    /// cancelled read (the server kept going, and its reply may already be written) and for
    /// every refusal a retry would only repeat.
    public var isTransient: Bool {
        switch self {
        case .failed(let failure):
            guard let code = failure.code else {
                return false
            }
            return Self.transientCodes.contains(code)
        case .refused(.server(let error)):
            return Self.transientCodes.contains(error.code)
        case .refused(.unexpectedStatus(let status, _, _)):
            return status == Self.serviceUnavailableStatus
        case .refused(.transport(let error)):
            return error != .cancelled
        case .refused:
            return false
        case .stream(let error):
            return error == .connectionLost
        }
    }
}
