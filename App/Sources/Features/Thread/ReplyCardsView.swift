// ABOUTME: Draws the cards under an agent's reply with DravrDesign: choices, a reconnect, claims, a list, charts, a route, a plan.
// ABOUTME: A choice that posts back sends its value as the next message; one that links opens it; a reconnect connects.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// What a reconnect card does when tapped: in the caller's own thread, the signed-in shell's
/// connect in the app, in the order Settings runs it, when it knows the provider; the link
/// otherwise, and anywhere a reply may be about someone else's account.
struct ReconnectAction {
    private let run: ((ReconnectPrompt) -> Void)?

    /// Creates the action; with no `run`, as outside the signed-in shell, the card opens its link.
    init(_ run: ((ReconnectPrompt) -> Void)? = nil) {
        self.run = run
    }

    /// Runs the reconnect of `prompt`. Returns `false` when no shell runs one.
    func callAsFunction(_ prompt: ReconnectPrompt) -> Bool {
        guard let run else {
            return false
        }
        run(prompt)
        return true
    }
}

extension EnvironmentValues {
    /// The reconnect a reply's reconnect card runs: the link, unless the thread on screen is the
    /// caller's own and passes its cards ``readerReconnect``.
    @Entry var reconnect = ReconnectAction()
    /// The signed-in shell's reconnect of the caller's own account, which only a thread that is the
    /// caller's own (``ThreadAddress/isCallersOwn``) hands its cards as ``reconnect``.
    @Entry var readerReconnect = ReconnectAction()
}

/// The cards of one reply, in the server's order.
struct ReplyCardsView: View {
    let cards: [ReplyBlock]
    /// Sends a control's postback as the person's next message, showing its label in the meantime.
    let postback: (_ value: String, _ label: String) -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.reconnect) private var reconnect
    @Environment(\.locale) private var locale

    var body: some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                ForEach(Array(cards.enumerated()), id: \.offset) { card in
                    self.card(card.element)
                }
            }
        }
    }

    @ViewBuilder private func card(_ block: ReplyBlock) -> some View {
        switch block {
        case .actions(let actions):
            ReplyChoices(title: actions.title, choices: choices(actions))
        case .reconnect(let prompt):
            reconnectCard(prompt)
        case .verdicts(let chips):
            ClaimChips(
                chips.map {
                    ClaimChips.Claim(
                        claim: $0.claim, status: ThreadWording.claimStatus(contradicted: $0.contradicted),
                        isContradicted: $0.contradicted)
                })
        case .envelopeNotice(let notice):
            SystemNote(lines: notice.lines, heading: notice.heading, symbol: "checkmark.shield")
        case .activityList(let text):
            PreformattedCard(text)
        case .sceneImage(let url, _, let caption):
            if let address = URL(string: url) {
                ChartImageCard(url: address, caption: caption, spokenLabel: chartLabel(caption))
            }
        case .scene(let blocks):
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                scene(block)
            }
        case .workoutPlan(let plan, _, _):
            PlanCardView(plan: plan)
        case .prose, .notice, .unsupported:
            // Not cards: `ReplyLayout.isCard` keeps them out of the list this view is given.
            EmptyView()
        }
    }

    /// A reconnect: the shell's connect in the app when it runs one, the server's link otherwise.
    private func reconnectCard(_ prompt: ReconnectPrompt) -> some View {
        let words = ReconnectWords(prompt)
        return ReconnectCard(
            before: words.before,
            actionLabel: String(localized: L10n.Companion.Sources.reconnect(provider: prompt.displayName)),
            after: words.after
        ) {
            if !reconnect(prompt) {
                open(prompt.url)
            }
        }
    }

    /// A chart, a table or a route of a scene block; any other block of the array has no card.
    @ViewBuilder private func scene(_ block: RenderBlock) -> some View {
        switch block {
        case .chart(let chart):
            SceneChartView(chart, spokenLabel: chartLabel(chart.summary))
        case .table(let table):
            SceneTableView(table)
        case .route(let route):
            RouteCardView(route: route, words: RouteWording.words(for: route, locale: locale))
        case .workoutPlan, .unsupported:
            EmptyView()
        }
    }

    private func choices(_ actions: MessageActions) -> [ReplyChoices.Choice] {
        actions.actions.enumerated().compactMap { index, action in
            switch action.actionType {
            case MessageAction.postback:
                ReplyChoices.Choice(id: index, label: action.label, opensLink: false) {
                    postback(action.value, action.label)
                }
            case MessageAction.url:
                ReplyChoices.Choice(id: index, label: action.label, opensLink: true) {
                    open(action.value)
                }
            default:
                // A kind of control this build does not know does nothing, so it is not offered.
                nil
            }
        }
    }

    private func chartLabel(_ caption: String?) -> String {
        guard let caption, !caption.isEmpty else {
            return String(localized: L10n.Chat.chartAlt)
        }
        return String(localized: L10n.Chat.chartAria(summary: caption))
    }

    private func open(_ address: String) {
        // The server sends absolute URLs; one that does not parse has nowhere to go.
        guard let url = URL(string: address) else {
            return
        }
        openURL(url)
    }
}
