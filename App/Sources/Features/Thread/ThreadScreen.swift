// ABOUTME: One thread: the agent's prose on the page, people in bubbles, the reply as it streams, and the composer.
// ABOUTME: Draws ThreadStore's rows through ThreadTimeline; follows new content at the bottom and holds still when read back.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// A thread on screen, read and written through its store.
///
/// A room's group is read here, once per thread, because its agent's title names the agent in
/// the header, on every reply, in the "is writing" line and on the composer alike, and its human
/// coach's id marks that member's lines.
struct ThreadScreen<Strip: View>: View {
    let store: ThreadStore
    /// The room's group, for a thread that is a room; `nil` otherwise.
    let group: RoomGroupModel?
    let address: ThreadAddress
    @ViewBuilder let strip: Strip
    @State private var draft = ""
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true
    @FocusState private var isComposing: Bool
    @Environment(CheckInStore.self) private var checkIn: CheckInStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BorealTokens.Colors.surface)
            .safeAreaInset(edge: .bottom) {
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
                ToolbarItem(placement: .principal) {
                    if address.isRoom {
                        RoomHeader(
                            address: address, group: group?.group.value, agentName: agentName,
                            memberCount: store.members.count)
                    } else {
                        RoomTitle(name: title, subtitle: subtitle, avatar: .mark)
                    }
                }
            }
            .task { await store.load() }
            .task { await group?.load() }
            // The card of an answer the server took is in the thread: read it.
            .onChange(of: checkIn?.deliveredCount) {
                Task { await store.refresh() }
            }
            // From the first value too: a thread opened while the scene is not active, such as
            // from a notification, must not start out polling as if it were on screen.
            .onChange(of: scenePhase, initial: true) { _, phase in
                Task { await store.setForeground(phase == .active) }
            }
            // A reply that streamed here is not marked read by the server: mark it once it is on
            // screen, in the foreground, with no turn still writing.
            .task(id: readMarker) {
                guard readMarker != nil else {
                    return
                }
                await store.markRead()
            }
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
            if store.rows.isEmpty, store.reply == nil, store.awaitingSince == nil {
                ContentState(.empty, symbol: "bubble.left", title: String(localized: L10n.Companion.Thread.empty))
            } else {
                ThreadTranscript(
                    store: store, agentName: agentName, humanCoachID: group?.group.value?.coachUserID,
                    position: $position, isAtBottom: $isAtBottom, postback: postback
                )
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

    private var composer: some View {
        ComposerBar(
            text: $draft,
            prompt: String(
                localized: address.isRoom
                    ? L10n.Companion.Thread.Composer.placeholderGroup
                    : L10n.Companion.Thread.Composer.placeholder(name: agentName)),
            fieldLabel: String(
                localized: address.isRoom
                    ? L10n.Companion.Thread.Composer.labelGroup
                    : L10n.Companion.Thread.Composer.label(name: agentName)),
            focus: $isComposing,
            primary: primary
        )
        // A send waits for the first read: the store refuses one made earlier.
        .environment(\.isEnabled, store.loadState == .loaded)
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
        guard store.loadState == .loaded, store.reply == nil, scenePhase == .active else {
            return nil
        }
        return RoomThread.readMarkerRowID(in: store.rows)
    }

    /// The line under the title of a thread that is not a room: the agent, unless the title names it.
    private var subtitle: String {
        ThreadWording.subtitle(ThreadSubtitle(address: address, agentName: agentName, memberCount: 0))
    }

    private var title: String {
        address.title.isEmpty ? String(localized: L10n.Chat.untitledChat) : address.title
    }

    /// The agent's name, one for the whole thread: the room's group's agent, else the agent bound
    /// to the conversation, else the product's.
    private var agentName: String {
        ThreadAgent.title(groupAgentTitle: group?.group.value?.agentTitle, conversationAgentTitle: address.agentTitle)
            ?? String(localized: "brand.name")
    }
}
