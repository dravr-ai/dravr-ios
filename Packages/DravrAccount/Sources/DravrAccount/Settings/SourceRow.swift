// ABOUTME: What one data-source row of the settings shows and offers, decided from the card the server sent.
// ABOUTME: The app words it; this decides which status, which line under it, and which step its button runs.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The provider notice a connect owes before it starts, by the card that owes it.
public enum ProviderNotice: Equatable, Sendable {
    /// TrainingPeaks' terms.
    case trainingPeaks
    /// COROS' terms.
    case coros
    /// WHOOP's data authorization.
    case whoop

    /// The notice `card` owes, when ``ConnectPlan/noticeRequired(for:)`` says it owes one.
    public init?(owedBy card: ProviderCard) {
        guard ConnectPlan.noticeRequired(for: card) else {
            return nil
        }
        switch card.provider {
        case AccountSignInTarget.trainingpeaks.cardKey: self = .trainingPeaks
        case AccountSignInTarget.coros.cardKey: self = .coros
        case Self.whoopCardKey: self = .whoop
        default: return nil
        }
    }

    private static let whoopCardKey = "whoop"
}

/// What a row's button does.
public enum SourceAction: Equatable, Sendable {
    /// Opens the provider's authorization in the system's web authentication sheet, after the
    /// notice and the offered consents when the card has them.
    case authorize(provider: String, notice: ProviderNotice?, offered: [OfferedConsent])
    /// Opens the Intervals.icu form on `path`.
    case intervals(IntervalsConnectPath)
    /// Opens the provider's own sign-in page in the app's web view, after the notice and the
    /// offered consents when the card has them, and hands the session it opens to the server.
    case accountSignIn(AccountSignInTarget, notice: ProviderNotice?, offered: [OfferedConsent])
    /// Opens that sign-in to bring a connected card's past workouts in.
    case addHistory(AccountSignInTarget)
}

/// The coach link a card shows under its status.
public enum DelegationLine: Equatable, Sendable {
    /// The card is read through `coach`'s account.
    case connectedThrough(coach: String)
    /// `coach` asked to link the card in `group`, and waits for the person's answer.
    case pendingLink(coach: String, group: String)
}

/// One row of the data-sources screen.
///
/// ```swift
/// ForEach(cards.map(SourceRow.init)) { row in
///     LabeledContent(row.card.displayName) { statusText(row.status) }
/// }
/// ```
public struct SourceRow: Equatable, Identifiable, Sendable {
    /// The card the row is built from.
    public let card: ProviderCard
    /// What the row says about the connection.
    public let status: CardStatus
    /// What the row's button does; `nil` when the card needs nothing from the person.
    public let action: SourceAction?
    /// Whether the row offers to disconnect: a connected card that is not read through a coach.
    public let canDisconnect: Bool
    /// The coach link, when a group's coach reads or asked to read this provider.
    public let delegation: DelegationLine?

    /// The card's key.
    public var id: String { card.provider }

    /// The provider's mark the row's tile draws; `nil` keeps the tile's initial.
    public var mark: ProviderMark? { ProviderMark(cardKey: card.provider) }

    /// Whether the row offers the AI-use consent switch.
    public var offersAIConsent: Bool { card.connected && card.aiConsent != nil }
    /// Whether the row offers the workout-transfer consent switch.
    public var offersTransferConsent: Bool { card.connected && card.transferConsent != nil }

    /// Builds the row of `card`.
    public init(_ card: ProviderCard) {
        self.card = card
        status = ConnectPlan.status(of: card)
        action = Self.action(for: card, status: status)
        canDisconnect = card.connected && card.connectionType != .delegated
        delegation = card.delegation.map { link in
            link.status == .proposed
                ? .pendingLink(coach: link.coachDisplayName, group: link.groupName)
                : .connectedThrough(coach: link.coachDisplayName)
        }
    }

    /// What a connect link to this card runs: the account sign-in of its provider in place of the
    /// row's own step, carrying the notice and the consents that step carries, or the row's history
    /// sign-in. The screen runs it as it runs ``action``, terms first when they are owed. `nil` when
    /// the card asks nothing of the person or has no account sign-in.
    public var linkAction: SourceAction? {
        guard let target = AccountSignInTarget(cardKey: card.provider), let action else {
            return nil
        }
        switch action {
        case .authorize(_, let notice, let offered), .accountSignIn(_, let notice, let offered):
            return .accountSignIn(target, notice: notice, offered: offered)
        case .addHistory:
            return action
        case .intervals:
            return nil
        }
    }

    /// The row a chat reconnect link for the provider `slug` opens in the app: the card the slug
    /// names (``ConnectPlan/card(forSlug:in:)``) while it asks something of the person. `nil` when
    /// the app has no such card or the card asks nothing, and the link opens the server's own page.
    public static func reconnecting(slug: String, in cards: [ProviderCard]) -> Self? {
        guard let card = ConnectPlan.card(forSlug: slug, in: cards) else {
            return nil
        }
        let row = Self(card)
        return row.action == nil ? nil : row
    }

    /// The step behind the row's button. Only a card that asks something of the person has one:
    /// one to connect, one to reconnect, one whose sync waits on its notice.
    private static func action(for card: ProviderCard, status: CardStatus) -> SourceAction? {
        switch status {
        case .connect, .reconnect, .authorizeOwed:
            break
        case .historyNeeded:
            return ConnectPlan.historySignIn(for: card).map(SourceAction.addHistory)
        case .connected, .historyImported:
            return nil
        }
        switch ConnectPlan.step(for: card) {
        case .authorize(let provider):
            return .authorize(
                provider: provider, notice: ProviderNotice(owedBy: card),
                offered: ConnectPlan.offeredConsents(for: card))
        case .intervals(let path):
            return .intervals(path)
        case .accountSignIn(let target):
            return .accountSignIn(
                target, notice: ProviderNotice(owedBy: card), offered: ConnectPlan.offeredConsents(for: card))
        case .none:
            return nil
        }
    }
}
