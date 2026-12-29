// ABOUTME: One thread: the agent's prose on the page, people in bubbles, the reply as it streams, and the composer.
// ABOUTME: Draws ThreadStore's rows through ThreadTimeline; follows new content at the bottom and holds still when read back.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// A thread on screen, read and written through its store.
///
/// A room's group is read here, once per thread, because its agent's title names the agent in
/// the header, on every reply, in the "is writing" line and on the composer alike, and its human
/// coach's id marks that member's lines. In the reader's own thread the agent speaks as the
/// product in all those places instead (``AgentNaming``), and the line under the title alone names
/// the agent that leads it (``OwnThreadHeader``).
struct ThreadScreen<Strip: View>: View {
    let store: ThreadStore
    /// The room's group, for a thread that is a room; `nil` otherwise.
    let group: RoomGroupModel?
    let address: ThreadAddress
    /// The athlete a coach's own thread is about, when the thread is that work thread: every line
    /// of it is the coach's and the agent's alone.
    var workThreadAthlete: String?
    /// The coach's draft of the athlete's plan, for a thread with a private lane or a coach's own
    /// thread about an athlete; `nil` for any other thread.
    var planDraft: PlanDraftModel?
    /// Whether the bar's centre names the thread; false where it belongs to the screen around it.
    var showsTitle = true
    @ViewBuilder let strip: Strip
    @State private var draft = ""
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true
    @FocusState private var isComposing: Bool
    @Environment(CheckInStore.self) private var checkIn: CheckInStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isPageShown) private var isPageShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.readerReconnect) private var readerReconnect
    @Environment(\.readerOpenPlanWeek) private var readerOpenPlanWeek

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BorealTokens.Colors.surface)
            // A bar, not a plain inset: the transcript under it takes the system's scroll edge
            // effect, so a line read back behind the dock does not cross the composer's words.
            .safeAreaBar(edge: .bottom) {
                ThreadDock {
                    jumpToLatest
                } strip: {
                    // The keyboard leaves little room for the thread, the more so at the
                    // accessibility sizes: while the person writes, the strip steps aside.
                    if !isComposing {
                        strip
                    }
                } composer: {
                    composer
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showsTitle {
                    title
                }
            }
            // The store is told whether the thread is watched before its first read, which marks the
            // thread read on the server only when it is.
            .task {
                await store.setForeground(isWatched)
                await store.load()
            }
            .task { await group?.load() }
            // Only a header names who leads: a thread drawn without one never asks.
            .task {
                if showsTitle {
                    await store.lead?.show()
                }
            }
            // The card of an answer the server took is in the thread: read it.
            .onChange(of: checkIn?.deliveredCount) {
                Task { await store.refresh() }
            }
            // From the first value too: a thread opened while the scene is not active, such as
            // from a notification, must not start out polling as if it were on screen.
            .onChange(of: isWatched, initial: true) { _, watched in
                Task { await store.setForeground(watched) }
            }
            // The keyboard would otherwise stay over the page the person went to.
            .onChange(of: isPageShown) { _, shown in
                if !shown {
                    isComposing = false
                }
            }
            // A reply that streamed here is not marked read by the server, nor is what other members
            // wrote in the room: mark the newest of them once it is on screen, in the foreground,
            // with no turn still writing.
            .task(id: readMarker) {
                guard readMarker != nil else {
                    return
                }
                await store.markRead()
            }
            // The draft is read with the lane: on opening, and again whenever a private row joins
            // it, since the agent's reply there is what saves a draft.
            .task(id: draftRead) {
                guard let draftRead else {
                    return
                }
                await planDraft?.load(conversationID: draftRead.conversationID)
            }
    }

    /// What the bar's centre names: the athlete a coach's thread is with, the room, or the thread.
    private var title: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if let athlete = coachedAthlete {
                RoomTitle(name: athlete, subtitle: coachSubtitle(athlete), avatar: .initials(Initial.of(athlete)))
            } else if address.isRoom {
                RoomHeader(
                    address: address, group: group?.group.value, agentName: agentName,
                    memberCount: store.members.count)
            } else if address.isCallersOwn {
                OwnThreadHeader(
                    store: store, name: threadName, subtitle: subtitle, takesMessages: !address.isOutsideApp,
                    postback: postback)
            } else {
                RoomTitle(name: threadName, subtitle: subtitle, avatar: .mark)
            }
        }
    }

    /// Whether the person is looking at the thread: the app is active, and the page the thread is on
    /// is the one shown.
    private var isWatched: Bool {
        scenePhase == .active && isPageShown
    }

    /// When the draft is read again: the coach's thread the draft is read through, and the newest
    /// private row. `nil` while the room's private lane has no thread yet, or with no draft card.
    private var draftRead: DraftRead? {
        guard planDraft != nil else {
            return nil
        }
        let conversationID = workThreadAthlete != nil ? store.conversationID : store.laneConversationID
        guard let conversationID else {
            return nil
        }
        let newest = store.rows.last { workThreadAthlete != nil || $0.audience == .privateLane }
        return DraftRead(conversationID: conversationID, newestPrivateRow: newest?.id)
    }

    @ViewBuilder private var content: some View {
        switch store.loadState {
        case .idle, .loading:
            LoadingState(String(localized: L10n.Common.loading))
        case .failed:
            ContentState(
                .failure, symbol: "exclamationmark.bubble", title: String(localized: L10n.Companion.Thread.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await store.load() }
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
        case .loaded:
            if store.rows.isEmpty, store.reply == nil, store.awaitingSince == nil, offersStarters {
                start
                    // Read each time the empty thread is shown: the server counts each read as one
                    // showing of its starters.
                    .task { await store.loadStarters() }
            } else if store.rows.isEmpty, store.reply == nil, store.awaitingSince == nil {
                ContentState(.empty, symbol: "bubble.left", title: String(localized: L10n.Companion.Thread.empty))
                    .safeAreaInset(edge: .top) {
                        // A coach's own thread says who reads it before anything is written in it.
                        if let workThreadAthlete {
                            PrivateLaneNote(athleteName: workThreadAthlete)
                                .padding(.horizontal, BorealTokens.Spacing.medium)
                                .padding(.top, BorealTokens.Spacing.small)
                        }
                    }
            } else {
                ThreadTranscript(
                    store: store, naming: naming, humanCoachID: group?.group.value?.coachUserID,
                    workThreadAthlete: workThreadAthlete, planDraft: planDraft, position: $position,
                    isAtBottom: $isAtBottom,
                    postback: postback
                )
                // A reconnect connects the caller's account only in their own thread; in a room or
                // a coach's thread about an athlete it may name someone else's, and opens its link.
                .environment(\.reconnect, address.isCallersOwn ? readerReconnect : ReconnectAction())
                // So does a plan card's line about later weeks open the reader's own Week view.
                .environment(\.openPlanWeek, address.isCallersOwn ? readerOpenPlanWeek : OpenPlanWeekAction())
                .safeAreaInset(edge: .top) {
                    if let error = store.refreshError {
                        RefreshFailureBar(error: error) {
                            Task { await store.refresh() }
                        }
                    }
                }
            }
        }
    }

    /// Whether an empty thread offers the server's starters: the reader's own thread alone, whose
    /// agent they are ranked for. A room's first line reaches every member, and a coach's thread
    /// about an athlete or an outside app's thread starts no use case of the reader's.
    private var offersStarters: Bool {
        address.isCallersOwn && workThreadAthlete == nil && !address.isOutsideApp
    }

    /// The reader's own thread before its first message, with the starters the server offers; a
    /// tap sends a starter's postback as a reply's chip does.
    private var start: some View {
        ThreadStart(
            title: String(localized: L10n.Companion.Thread.Start.title(name: agentName)),
            message: String(localized: L10n.Companion.Thread.Start.body(name: agentName)),
            startersTitle: String(localized: L10n.Companion.Thread.Start.starters),
            starters: store.starters.enumerated().map { index, starter in
                ReplyChoices.Choice(id: index, label: starter.label, opensLink: false) {
                    postback(starter.postback, label: starter.label)
                }
            })
    }

    /// Whether the transcript is what the screen shows, rather than a loading, failed or empty state.
    private var showsTranscript: Bool {
        store.loadState == .loaded && !(store.rows.isEmpty && store.reply == nil && store.awaitingSince == nil)
    }

    /// The way down to the latest messages, offered in the dock while the reader has scrolled
    /// back, where it covers none of the text they are reading.
    @ViewBuilder private var jumpToLatest: some View {
        if showsTranscript, !isAtBottom {
            GlassCircleButton(
                symbol: "arrow.down", accessibilityLabel: String(localized: L10n.Companion.Thread.jumpToLatest)
            ) {
                if reduceMotion {
                    position.scrollTo(edge: .bottom)
                } else {
                    withAnimation { position.scrollTo(edge: .bottom) }
                }
            }
            .transition(reduceMotion ? .identity : .opacity)
        }
    }

    @ViewBuilder private var composer: some View {
        if let lane = store.privateLane {
            // At the accessibility sizes the choice sits over the field, which keeps the width.
            let layout =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.small))
                : AnyLayout(HStackLayout(alignment: .bottom, spacing: BorealTokens.Spacing.small))
            layout {
                AudienceMenu(audience: audience, agentName: agentName)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                composerBar(prompt: lanePrompt(lane), fieldLabel: lanePrompt(lane))
            }
        } else {
            composerBar(prompt: prompt, fieldLabel: fieldLabel)
        }
    }

    private func composerBar(prompt: String, fieldLabel: String) -> some View {
        ComposerBar(text: $draft, prompt: prompt, fieldLabel: fieldLabel, focus: $isComposing, primary: primary)
            // A send waits for the first read: the store refuses one made earlier. An outside
            // app's thread takes none at all: the server refuses a post on it.
            .environment(\.isEnabled, store.loadState == .loaded && !address.isOutsideApp)
    }

    private var prompt: String {
        // An outside app's thread is read here and answered from that app, which the disabled
        // composer says in place of whom a line would go to.
        if address.isOutsideApp {
            return String(localized: L10n.Chat.outsideAppThreadReadOnly)
        }
        if let workThreadAthlete {
            return String(
                localized: L10n.Companion.Coach.Room.placeholderPrivate(agent: agentName, name: workThreadAthlete))
        }
        return String(
            localized: address.isRoom
                ? L10n.Companion.Thread.Composer.placeholderGroup
                : L10n.Companion.Thread.Composer.placeholder(name: agentName))
    }

    private var fieldLabel: String {
        if address.isOutsideApp || workThreadAthlete != nil {
            return prompt
        }
        return String(
            localized: address.isRoom
                ? L10n.Companion.Thread.Composer.labelGroup
                : L10n.Companion.Thread.Composer.label(name: agentName))
    }

    /// The prompt of a room with a private lane, which says who reads the next message.
    private func lanePrompt(_ lane: PrivateLane) -> String {
        String(
            localized: store.audience == .privateLane
                ? L10n.Companion.Coach.Room.placeholderPrivate(agent: agentName, name: lane.athleteName)
                : L10n.Companion.Coach.Room.placeholderRoom(name: lane.athleteName, agent: agentName))
    }

    /// The composer's audience, kept on the store so a send reads it.
    private var audience: Binding<MessageAudience> {
        Binding(get: { store.audience }, set: { store.audience = $0 })
    }

    /// The athlete a coach's thread is with: the room's one athlete, or the one a work thread is about.
    private var coachedAthlete: String? {
        store.privateLane?.athleteName ?? workThreadAthlete
    }

    private func coachSubtitle(_ athlete: String) -> String {
        String(
            localized: store.privateLane != nil
                ? L10n.Companion.Coach.Room.subtitleRoom(name: athlete, agent: agentName)
                : L10n.Companion.Coach.Room.subtitlePrivate(agent: agentName, name: athlete))
    }

    private var primary: ComposerBar.Primary {
        if store.reply != nil {
            return .stop(label: String(localized: L10n.Chat.stopTurnAria)) {
                Task { await store.stop() }
            }
        }
        return .send(label: String(localized: L10n.Companion.Thread.Composer.send)) {
            let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            draft = ""
            Task { await store.send(text) }
        }
    }

    /// Sends a tapped control's postback, showing its label until the server echoes the line.
    private func postback(_ value: String, label: String) {
        Task { await store.send(value, display: label, origin: .chip) }
    }

    /// The row the read marker should reach, or `nil` while nothing should be marked.
    private var readMarker: String? {
        guard store.loadState == .loaded, store.reply == nil, isWatched else {
            return nil
        }
        return RoomThread.readMarkerRowID(in: store.rows)
    }

    /// The line under the title of a thread that is not a room: the agent that leads the reader's
    /// own thread; elsewhere the agent, unless the title names it.
    private var subtitle: String? {
        ThreadSubtitle(address: address, agentName: agentName, memberCount: 0, leadName: store.lead?.name)
            .map(ThreadWording.subtitle)
    }

    /// The thread's name: the product's for the reader's own thread, else the server's title.
    private var threadName: String {
        let name = address.name(productName: String(localized: "brand.name"))
        return name.isEmpty ? String(localized: L10n.Chat.untitledChat) : name
    }

    /// How the thread names its agent: as the product in the reader's own thread; elsewhere the
    /// room's group's agent, else the agent bound to the conversation, else the product's.
    private var naming: AgentNaming {
        AgentNaming(
            address: address, groupAgentTitle: group?.group.value?.agentTitle,
            productName: String(localized: "brand.name"))
    }

    /// The agent's name, one for the whole thread.
    private var agentName: String {
        naming.name
    }
}

extension EnvironmentValues {
    /// Whether the page this view sits on is the one shown. A paged view keeps its other page alive
    /// beside it, and a thread there must not count as read, nor poll, until the person is on it.
    @Entry var isPageShown = true
}

/// What the draft card's read follows: the coach's thread and its newest private row.
private struct DraftRead: Equatable {
    let conversationID: String
    let newestPrivateRow: String?
}
