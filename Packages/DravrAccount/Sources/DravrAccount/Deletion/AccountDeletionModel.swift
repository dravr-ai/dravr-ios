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
    /// The provider cards, read for the names the preview's provider keys stand for.
    public private(set) var cards = Loadable<[ProviderCard]>()

    private let session: SessionManager
    private let endpoints: AccountDeletionEndpoints
    private let providers: ProviderEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
        self.endpoints = AccountDeletionEndpoints(session: session)
        self.providers = ProviderEndpoints(session: session)
    }

    /// The providers the delete disconnects, by the names on their cards once the cards are read.
    public var providerNames: [String] {
        preview.value?.providerNames(cards: cards.value ?? []) ?? []
    }

    /// Loads the preview and the provider cards. Call it again to refresh.
    public func load() async {
        async let previewRead: Void = loadPreview()
        async let cardsRead: Void = loadCards()
        _ = await (previewRead, cardsRead)
    }

    private func loadPreview() async {
        let ticket = preview.begin()
        do {
            preview.succeed(try await endpoints.preview(), for: ticket)
        } catch {
            preview.fail(error, for: ticket)
        }
    }

    private func loadCards() async {
        let ticket = cards.begin()
        do {
            cards.succeed(try await providers.cards(), for: ticket)
        } catch {
            cards.fail(error, for: ticket)
        }
    }

    /// Deletes the account. On success the session on this device ends, which moves
    /// `SessionModel.state` to signed out with ``SignOutReason/accountDeleted(_:)`` and the receipt; the server has already ended every other device's.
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
                await loadPreview()
            }
            return .refused(refusal)
        }
        await session.signOutDeletedAccount(receipt: result.receipt)
        deleting.succeed()
        return .deleted(result)
    }
}
