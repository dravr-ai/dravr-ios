// ABOUTME: The observable data sources: the provider cards, and the connects a native client can run.
// ABOUTME: Every connect and disconnect ends by reading the cards again, because the server is the truth.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import Foundation
public import Observation

/// How an authorization ended.
public enum AuthorizationOutcome: Equatable, Sendable {
    /// The server redirected back; the cards have been read again.
    case returned(AuthorizationReturn)
    /// The person closed the sheet. Nothing changed.
    case cancelled
    /// The seat the card was shown is gone. The cards have been read again: follow the card's
    /// step as it is now.
    case planChanged
    /// The start was refused or the sheet failed; ``DataSourcesModel/action`` says why.
    case failed
    /// Another connect, disconnect or consent change was in flight, so nothing was sent.
    case busy
}

/// What a data-sources screen renders from and acts through.
///
/// ```swift
/// @State private var sources = DataSourcesModel(session: session)
/// @Environment(\.webAuthenticationSession) private var webAuthenticationSession
/// ...
/// .task { await sources.load() }
///
/// switch ConnectPlan.step(for: card) {
/// case .authorize(let provider):
///     await sources.authorize(provider, presenting: SystemWebAuthentication(webAuthenticationSession))
/// ...
/// }
/// ```
///
/// The screen decides the step with ``ConnectPlan`` and shows the provider's notice first when
/// ``ConnectPlan/noticeRequired(for:)`` says so; this model runs the step.
@MainActor
@Observable
public final class DataSourcesModel {
    /// The provider cards, in the server's order.
    public private(set) var cards = Loadable<[ProviderCard]>()
    /// Where each provider is signed in to from the app's own web view.
    public private(set) var browserSignIns = Loadable<[BrowserSignIn]>()
    /// The connect, disconnect or consent change in flight, or why the last one failed.
    public private(set) var action = SaveState()
    /// Why the web authentication sheet failed, when it did. Cleared when the next one opens.
    public private(set) var sheetFailure: WebAuthenticationError?

    /// The routes; an ``AccountSignInModel`` this model's screen opens signs in through them too.
    let endpoints: ProviderEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = ProviderEndpoints(session: session)
    }

    /// Loads the cards. Call it again to refresh; the cards shown stay until the newer ones
    /// arrive.
    public func load() async {
        let ticket = cards.begin()
        do {
            cards.succeed(try await endpoints.cards(), for: ticket)
        } catch {
            cards.fail(error, for: ticket)
        }
    }

    /// Loads where each provider is signed in to from the app's own web view.
    public func loadBrowserSignIns() async {
        let ticket = browserSignIns.begin()
        do {
            browserSignIns.succeed(try await endpoints.browserSignIns(), for: ticket)
        } catch {
            browserSignIns.fail(error, for: ticket)
        }
    }

    /// Runs a provider's authorization in the web authentication session `web` shows, then reads
    /// the cards again.
    ///
    /// - Parameters:
    ///   - provider: the name ``ConnectStep/authorize(provider:)`` carries.
    ///   - consents: what the person agreed to before the start.
    ///   - web: the system's web authentication session.
    /// - Returns: how the authorization ended.
    public func authorize(
        _ provider: String,
        consents: ConnectConsents = ConnectConsents(),
        presenting web: some WebAuthenticating
    ) async -> AuthorizationOutcome {
        guard action.begin() else {
            return .busy
        }
        sheetFailure = nil
        let start: AuthorizationStart
        do {
            start = try await endpoints.startAuthorization(provider: provider, consents: consents)
        } catch {
            action.fail(error)
            guard case .api(.server(let refusal)) = error, ConnectPlan.refusalReloadsCards(reason: refusal.reason)
            else {
                return .failed
            }
            await load()
            return .planChanged
        }
        let callback: URL
        do {
            callback = try await web.authenticate(
                at: start.authorizationURL, callbackScheme: FirstPartyClient.callbackScheme)
        } catch {
            action.succeed()
            if error == .cancelled {
                return .cancelled
            }
            sheetFailure = error
            return .failed
        }
        action.succeed()
        await load()
        return .returned(ProviderAuthorization.readReturn(callback))
    }

    /// Links Intervals.icu with an API key, then reads the cards again. Returns the linked
    /// account, or `nil` when the server refused; ``action`` then says why.
    public func linkIntervals(athleteID: String, apiKey: String) async -> IntervalsLink? {
        guard action.begin() else {
            return nil
        }
        do {
            let link = try await endpoints.linkIntervals(athleteID: athleteID, apiKey: apiKey)
            action.succeed()
            await load()
            return link
        } catch {
            action.fail(error)
            return nil
        }
    }

    /// Hands the server the session the person opened in the app's web view, then reads the
    /// cards again when it connected. Returns the server's answer, or `nil` when another write is
    /// in flight and nothing was sent.
    ///
    /// - Throws: ``AccountError``, the request's own failure, which ``action`` records too.
    public func handOverBrowserSignIn(
        target: AccountSignInTarget,
        cookies: [BrowserSignInCookie],
        consents: ConnectConsents = ConnectConsents()
    ) async throws(AccountError) -> AccountSignInStep? {
        guard action.begin() else {
            return nil
        }
        do {
            let step = try await endpoints.handOverBrowserSignIn(target: target, cookies: cookies, consents: consents)
            action.succeed()
            if case .connected = step {
                await load()
            }
            return step
        } catch {
            action.fail(error)
            throw error
        }
    }

    /// Disconnects `card`, then reads the cards again. Returns whether the server did it.
    @discardableResult
    public func disconnect(_ card: ProviderCard) async -> Bool {
        await change { endpoints throws(AccountError) in
            try await endpoints.disconnect(cardKey: card.provider)
        }
    }

    /// Gives or withdraws the consent to AI use of `card`'s data, then reads the cards again.
    /// Returns whether the server stored it.
    @discardableResult
    public func setAIConsent(_ granted: Bool, for card: ProviderCard) async -> Bool {
        await change { endpoints throws(AccountError) in
            try await endpoints.setAIConsent(granted, for: card.provider)
        }
    }

    /// Gives or withdraws the consent to Dravr sending `card`'s provider the person's data, then
    /// reads the cards again. Returns whether the server stored it.
    @discardableResult
    public func setTransferConsent(_ granted: Bool, for card: ProviderCard) async -> Bool {
        await change { endpoints throws(AccountError) in
            try await endpoints.setTransferConsent(granted, for: card.provider)
        }
    }

    private func change(_ write: (ProviderEndpoints) async throws(AccountError) -> Void) async -> Bool {
        guard action.begin() else {
            return false
        }
        do {
            try await write(endpoints)
        } catch {
            action.fail(error)
            return false
        }
        action.succeed()
        await load()
        return true
    }
}
