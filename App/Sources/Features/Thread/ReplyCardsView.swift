// ABOUTME: Draws the cards under an agent's reply with DravrDesign: choices, a reconnect, claims, a list, charts, a route, a plan.
// ABOUTME: A choice that posts back sends its value as the next message; one that links, and a reconnect, open the URL.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The cards of one reply, in the server's order.
struct ReplyCardsView: View {
    let cards: [ReplyBlock]
    /// Sends a control's postback as the person's next message, showing its label in the meantime.
    let postback: (_ value: String, _ label: String) -> Void
    @Environment(\.openURL) private var openURL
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
            let words = ReconnectWords(prompt)
            ReconnectCard(
                before: words.before,
                actionLabel: String(localized: L10n.Companion.Sources.reconnect(provider: prompt.displayName)),
                after: words.after
            ) {
                open(prompt.url)
            }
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
