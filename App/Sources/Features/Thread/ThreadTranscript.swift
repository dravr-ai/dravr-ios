// ABOUTME: The scrolling transcript of a thread: earlier pages on demand, days, entries, the reply being written, a failure.
// ABOUTME: Follows new content while the reader is at the bottom and holds still while they read back.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The transcript of one thread.
///
/// The screen owns where the transcript is scrolled and whether the reader is at its end, so the
/// way down to the latest messages can sit in the dock instead of over the text being read.
struct ThreadTranscript: View {
    let store: ThreadStore
    /// How the thread names its agent: as the product in the reader's own thread, else by its title.
    let naming: AgentNaming
    /// The room's human coach, once its group is read, whose lines carry that role.
    let humanCoachID: String?
    /// The athlete a coach's own thread is about, for a thread whose every line is private; `nil`
    /// for any other thread.
    let workThreadAthlete: String?
    /// The coach's draft of the athlete's plan, drawn last in the private lane; `nil` in a thread
    /// with no lane.
    let planDraft: PlanDraftModel?
    @Binding var position: ScrollPosition
    @Binding var isAtBottom: Bool
    let postback: (_ value: String, _ label: String) -> Void

    @Environment(CheckInStore.self) private var checkIn: CheckInStore?
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How close to the end the reader counts as at the bottom: a line's worth of slack, so a
    /// hairline of scroll does not stop the transcript following new content.
    nonisolated private static let bottomSlack: CGFloat = BorealTokens.Spacing.extraExtraLarge

    var body: some View {
        ScrollView {
            // Not lazy: a lazy stack estimates the height of rows it has not drawn, and the
            // bottom anchor then lands past the end while a reply grows. A thread holds one
            // window of rows at a time, plus the earlier pages the reader asked for.
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.mdMinus) {
                if let workThreadAthlete {
                    PrivateLaneNote(athleteName: workThreadAthlete)
                }
                if store.hasEarlier {
                    earlier
                }
                ForEach(segments) { segment in
                    switch segment {
                    case .shared(let items):
                        ForEach(items) { item in
                            line(item)
                        }
                    case .privateLane(let items):
                        // Lane rows exist only in a thread with a lane; without one they read as shared.
                        if let lane = store.privateLane {
                            PrivateLaneBlock(athleteName: lane.athleteName) {
                                ForEach(items) { item in
                                    line(item)
                                }
                            }
                        } else {
                            ForEach(items) { item in
                                line(item)
                            }
                        }
                    }
                }
                if let planDraft, planDraft.isShown {
                    draftCard(planDraft)
                }
                if let lane = store.privateLane, let error = store.laneError {
                    PrivateLaneFailure(athleteName: lane.athleteName, error: error) {
                        Task { await store.refresh() }
                    }
                }
                if let pending = checkIn?.pending {
                    PendingCheckInBubble(pending: pending)
                }
                if store.reply != nil || store.awaitingSince != nil {
                    if let lane = store.privateLane, store.turnAudience == .privateLane {
                        PrivateLaneBlock(athleteName: lane.athleteName) { pendingReply }
                    } else {
                        pendingReply
                    }
                }
                if let failed = store.failedTurn {
                    failure(failed)
                }
                if let notice = store.notice.flatMap(ThreadWording.notice) {
                    SystemNote(lines: [String(localized: notice)], symbol: "gauge.with.dots.needle.67percent")
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, BorealTokens.Spacing.medium)
            .padding(.vertical, BorealTokens.Spacing.small)
        }
        .scrollPosition($position)
        // The thread opens on its newest rows. Afterwards the end is held only while the reader
        // is there: a growing reply, a new row or the keyboard keep the end in view, and a reader
        // who scrolled back keeps the line they are reading where it is.
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(isAtBottom ? .bottom : nil, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .onScrollGeometryChange(for: EndView.self, of: EndView.init) { previous, current in
            // The keyboard rising, or the dock growing, shortens what is visible without changing
            // the content, and the size-change anchor follows only the content: left to it, a
            // reader at the end loses the newest rows under the composer, and a thread that fit its
            // screen reads as one read back. While the reader is at the end, the end is held.
            if previous.isAtEnd, current.visibleHeight < previous.visibleHeight {
                position.scrollTo(edge: .bottom)
                return
            }
            isAtBottom = current.isAtEnd
        }
        .onChange(of: sentCount) { previous, current in
            // The reader's own message always brings the end into view, wherever they were.
            guard current > previous else {
                return
            }
            if reduceMotion {
                position.scrollTo(edge: .bottom)
            } else {
                withAnimation { position.scrollTo(edge: .bottom) }
            }
        }
    }

    /// What the transcript's scroll geometry says about its end: whether it is in view, and how
    /// tall the stretch above the dock and the keyboard is.
    private struct EndView: Equatable {
        let isAtEnd: Bool
        let visibleHeight: CGFloat

        /// Reads `geometry`. The visible rect runs under the dock and the keyboard, which the bottom
        /// inset measures: the end counts as seen only above them, so a short thread read from its
        /// top with the keyboard up is not taken for one read to the end.
        nonisolated init(_ geometry: ScrollGeometry) {
            visibleHeight = geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
            isAtEnd =
                geometry.visibleRect.maxY - geometry.contentInsets.bottom
                >= geometry.contentSize.height - ThreadTranscript.bottomSlack
        }
    }

    /// The thread's lines, cut into what the room reads and the runs of the coach's private lane.
    private var segments: [ThreadSegment] {
        ThreadTimeline.segments(
            ThreadTimeline.items(for: store.rows, calendar: calendar, now: .now, humanCoachID: humanCoachID))
    }

    /// The draft card: inside the lane's block in a room, on its own in the coach's thread, whose
    /// every line is already private.
    @ViewBuilder private func draftCard(_ model: PlanDraftModel) -> some View {
        if let lane = store.privateLane {
            PrivateLaneBlock(athleteName: lane.athleteName) {
                PlanDraftCard(model: model, athleteName: lane.athleteName)
            }
        } else if let workThreadAthlete {
            PlanDraftCard(model: model, athleteName: workThreadAthlete)
        }
    }

    private var pendingReply: some View {
        PendingReplyView(reply: store.reply, awaitingSince: store.awaitingSince, naming: naming, postback: postback)
    }

    /// The reader's messages on screen, which grows when they send one.
    private var sentCount: Int {
        store.rows.count(where: \.isLocal)
    }

    @ViewBuilder private func line(_ item: ThreadItem) -> some View {
        switch item {
        case .day(let day, _):
            DayPill(ThreadWording.day(day))
        case .divider(_, let date):
            TopicRule(date.formatted(date: .abbreviated, time: .shortened))
        case .entry(let entry):
            ThreadEntryView(
                entry: entry, naming: naming,
                cards: ReplyLayout.cards(for: entry.row.message, streamed: store.replyBlocks[entry.id]),
                ownState: ownState(of: entry), postback: postback)
        }
    }

    /// The reader's message whose turn is on its way or failed carries that under its bubble. No
    /// failure here sends itself again (a retry waits on the person), so a failed one has the
    /// error mark rather than the clock of a message still on its way.
    private func ownState(of entry: ThreadEntry) -> OwnMessageState? {
        if let failed = store.failedTurn, failed.question.id == entry.id {
            return OwnMessageState(
                footnote: String(localized: ThreadWording.failure(TurnFailureWording(failed.reason))),
                delivery: .failed)
        }
        let isSending = entry.row.isLocal && store.reply?.hasStarted == false
        return isSending
            ? OwnMessageState(footnote: String(localized: L10n.Companion.Thread.sending), delivery: .sent) : nil
    }

    /// Why a turn failed and, when sending again may work, the way to do it. A failure whose
    /// message is drawn says why under its bubble; this line then only offers the retry.
    @ViewBuilder private func failure(_ failed: FailedTurn) -> some View {
        let isOnBubble = store.rows.contains { $0.id == failed.question.id }
        if !isOnBubble || failed.isRetryable {
            HStack(spacing: BorealTokens.Spacing.small) {
                if !isOnBubble {
                    StatusLine(
                        String(localized: ThreadWording.failure(TurnFailureWording(failed.reason))), tone: .error)
                }
                if failed.isRetryable {
                    Button(String(localized: L10n.Common.retry)) {
                        Task { await store.retry() }
                    }
                    .buttonStyle(BorealPillButtonStyle(.tonal))
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var earlier: some View {
        Button(String(localized: L10n.Companion.Thread.loadEarlier)) {
            Task { await store.loadEarlier() }
        }
        .buttonStyle(BorealPillButtonStyle(.neutral))
        .environment(\.isEnabled, !store.isLoadingEarlier)
        .frame(maxWidth: .infinity)
    }
}
