// ABOUTME: Asks the server again where the account stands, the way a waiting account's screen needs it.
// ABOUTME: A pending account renews its tokens, whose answer carries its status; an active one restores the session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// The "check again" of the waiting screen.
///
/// The standing itself is not kept here: `SessionModel.state` carries it, as
/// `.signedIn(user, standing:)`, and it changes there when this model's check learns something.
/// This model only runs the check that can learn it:
///
/// - while pending or suspended, `GET /api/auth/session` answers `403` and never says when the
///   account became active, so the check renews the tokens instead: the refresh answer carries
///   the user with its current status. A refresh refused for a suspended or pending account
///   keeps the session and sets that standing, which answers the check as well;
/// - while active, it restores the session, which reads the user again.
///
/// ```swift
/// @State private var check = StandingCheckModel(session: session)
/// Button(...) { Task { await check.recheck() } }
/// if check.checking.isSaving { ProgressView() }
/// ```
@MainActor
@Observable
public final class StandingCheckModel {
    /// The check in flight, or why the last one failed. A failed check keeps the session and the
    /// standing it had.
    public private(set) var checking = SaveState()

    private let session: SessionManager

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Asks the server where the account stands. Returns the state the session moved to.
    @discardableResult
    public func recheck() async -> AuthState {
        guard checking.begin() else {
            return await session.state
        }
        guard case .signedIn(_, let standing) = await session.state, standing != .active else {
            let state = await session.restore()
            checking.succeed()
            return state
        }
        do {
            try await session.renew()
            checking.succeed()
        } catch {
            // A renewal refused for the account's standing is the server's answer: the session
            // has taken that standing on.
            if AccountStanding(refusal: error, user: nil) != nil {
                checking.succeed()
            } else {
                checking.fail(.api(error))
            }
        }
        return await session.state
    }
}
