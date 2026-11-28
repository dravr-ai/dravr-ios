// ABOUTME: The observable account deletion: the preview a confirmation screen shows, and the delete.
// ABOUTME: A deleted account's session is ended on this device at once; a refusal leaves everything as it was.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// How a delete ended.
public enum DeletionOutcome: Equatable, Sendable {
    /// The account is gone and this device is signed out.
    case deleted(AccountDeletionResult)
    /// The server refused and touched nothing.
    case refused(DeletionRefusal)
    /// The delete failed; ``AccountDeletionModel/deleting`` says why. A failure part-way names,
    /// in the server's message, the providers already disconnected.
    case failed
    /// Another delete was already in flight, so nothing was sent; that one's outcome stands.
    case alreadyDeleting
}

/// What the "delete my account" screen renders from and acts through (App Store guideline
/// 5.1.1(v) requires the in-app path).
///
/// ```swift
/// @State private var deletion = AccountDeletionModel(session: session)
/// ...
/// .task { await deletion.load() }
/// let outcome = await deletion.delete(confirmEmail: typedEmail, password: typedPassword)
/// ```
@MainActor
@Observable
public final class AccountDeletionModel {
    /// What a delete would ask for and what blocks it.
    public private(set) var preview = Loadable<AccountDeletionPreview>()
    /// The delete in flight, or why the last one failed.
    public private(set) var deleting = SaveState()

    private let session: SessionManager
    private let endpoints: AccountDeletionEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
        self.endpoints = AccountDeletionEndpoints(session: session)
    }

    /// Loads the preview. Call it again to refresh.
    public func load() async {
        let ticket = preview.begin()
        do {
            preview.succeed(try await endpoints.preview(), for: ticket)
        } catch {
            preview.fail(error, for: ticket)
        }
    }

    /// Deletes the account. On success the session on this device ends, which moves
    /// `SessionModel.state` to signed out; the server has already ended every other device's.
    /// A refusal for blockers reloads the preview, which lists them.
    ///
    /// - Parameters:
    ///   - confirmEmail: the account's email, as the person typed it.
    ///   - password: the account's password, or `nil` when the preview asks for none.
    /// - Returns: how the delete ended.
    public func delete(confirmEmail: String, password: String?) async -> DeletionOutcome {
        guard deleting.begin() else {
            return .alreadyDeleting
        }
        let result: AccountDeletionResult
        do {
            result = try await endpoints.delete(confirmEmail: confirmEmail, password: password)
        } catch {
            deleting.fail(error)
            guard let refusal = DeletionRefusal(error) else {
                return .failed
            }
            if refusal == .blocked {
                await load()
            }
            return .refused(refusal)
        }
        await session.signOut()
        deleting.succeed()
        return .deleted(result)
    }
}
