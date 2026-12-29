// ABOUTME: The coach's home: who needs them, one athlete's card at a time under a strip of faces, then everyone who is fine.
// ABOUTME: Joins the morning digest and the roster through CoachQueue; a decision or « Traité » moves on to the next athlete.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The coach's page « Athlètes ». The page heads itself, because the bar over it belongs to both of
/// the coach's pages and stays still while they slide.
struct CoachTodayScreen: View {
    let model: CoachTodayModel
    let roster: CoachRosterModel
    let unread: CoachUnreadModel
    /// Opens an athlete's room, by their id and name.
    let open: (_ athleteUserID: String, _ name: String) -> Void
    /// Whether the digest has answered once, read or refused. The athletes wait for it: sorted before,
    /// they would change places under the coach's finger as the day arrived.
    @State private var dayAnswered = false
    /// The athlete whose face was tapped; `nil` follows the queue.
    @State private var chosen: String?

    var body: some View {
        let queue = CoachQueue(digest: model.digest.value, roster: roster.roster.value?.athletes ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
                heading(queue).padding(.horizontal, BorealTokens.Spacing.medium)
                if dayAnswered {
                    athletes(queue)
                } else {
                    LoadingState(String(localized: L10n.Common.loading))
                }
            }
            .padding(.bottom, BorealTokens.Spacing.large)
        }
        .refreshable {
            async let digest: Void = model.load()
            async let words: Void = unread.load()
            await roster.load()
            await roster.loadRest()
            _ = await (digest, words)
        }
        .background(BorealTokens.Colors.surface)
        .task { await roster.loadRest() }
        .onChange(of: model.digest.value != nil || model.digest.error != nil, initial: true) { _, answered in
            if answered {
                dayAnswered = true
            }
        }
    }

    // MARK: - The heading

    /// « 4 need you », or that all is clear, over the date and how many athletes share.
    private func heading(_ queue: CoachQueue) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(title(queue))
                .borealText(.largeTitle)
                .fontWeight(BorealTokens.Weight.bold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            if let digest = model.digest.value {
                Text(verbatim: CoachWording.subtitle(day: .now, sharing: digest.checkIns.sharing))
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
        }
        .padding(.horizontal, BorealTokens.Spacing.extraSmall)
    }

    /// A count only once the digest is read, since without it a report of pain is missing from the queue,
    /// and all clear only once the whole roster is read too; « Aujourd'hui » otherwise.
    private func title(_ queue: CoachQueue) -> LocalizedStringResource {
        guard dayAnswered, model.digest.value != nil else {
            return L10n.Companion.Coach.tabToday
        }
        guard queue.needing.isEmpty else {
            return L10n.Companion.Coach.Today.needYou(count: queue.needing.count)
        }
        let isWhole = roster.roster.value?.nextOffset == nil && !queue.calm.isEmpty
        return isWhole ? L10n.Companion.Coach.Today.allClear : L10n.Companion.Coach.tabToday
    }

    // MARK: - The athletes

    @ViewBuilder private func athletes(_ queue: CoachQueue) -> some View {
        if model.digest.value == nil, model.digest.error != nil {
            digestFailure
        }
        if !queue.needing.isEmpty || !queue.calm.isEmpty {
            CoachFaceStrip(
                needing: queue.needing.map(face), calm: queue.calm.map(face), selection: shown(in: queue)?.id
            ) { chosen = $0 }
        }
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
            outcome(queue)
            if let content = shown(in: queue) {
                card(content)
            }
            if let digest = model.digest.value, digest.checkIns.sharing > 0 {
                checkIns(digest.checkIns)
            }
            if !queue.calm.isEmpty {
                CoachCalmList(athletes: queue.calm, unread: unread) { open($0.userID, $0.name) }
            }
            if !queue.unread.isEmpty {
                CoachUnseenList(athletes: queue.unread) { open($0.userID, $0.name) }
            }
            if queue.needing.isEmpty, queue.calm.isEmpty, queue.unread.isEmpty {
                ContentState(
                    .empty, symbol: "person.2", title: String(localized: L10n.Companion.Coach.Athletes.empty))
            }
            rest
        }
        .padding(.horizontal, BorealTokens.Spacing.medium)
    }

    /// The athlete whose card is shown: the one tapped while they are still listed, else the most
    /// pressing. With nobody waiting and nobody tapped there is no card.
    private func shown(in queue: CoachQueue) -> CoachCardContent? {
        if let item = queue.needing.first(where: { $0.id == chosen }) {
            return CoachCardContent(item)
        }
        if let athlete = queue.calm.first(where: { $0.userID == chosen }) {
            return CoachCardContent(calm: athlete)
        }
        return queue.needing.first.map { CoachCardContent($0) }
    }

    private func card(_ content: CoachCardContent) -> some View {
        CoachAthleteCard(
            content: content, isDeciding: model.deciding.contains(content.id),
            isMarking: roster.marking.contains(content.id), failure: failure(of: content),
            decide: { call, decision in
                Task {
                    await model.decide(call, on: decision)
                    follow(content.id)
                }
            },
            markHandled: { athlete in
                Task {
                    await roster.markHandled(athlete)
                    follow(athlete.userID)
                }
            },
            open: { open(content.id, content.name) })
    }

    /// After a call on `athleteUserID` that landed, the queue leads again, so the next athlete shows. One
    /// tapped meanwhile stays, and so does an athlete who still needs the coach.
    private func follow(_ athleteUserID: String) {
        let queue = CoachQueue(digest: model.digest.value, roster: roster.roster.value?.athletes ?? [])
        if chosen == athleteUserID, !queue.needing.contains(where: { $0.id == athleteUserID }) {
            chosen = nil
        }
    }

    private func failure(of content: CoachCardContent) -> String? {
        if roster.markFailure == .handling(athleteUserID: content.id) {
            return String(localized: L10n.CoachHome.Action.treatFailed)
        }
        guard let note = model.note(for: content.id) else {
            return nil
        }
        let worded = CoachWording.note(note)
        return worded.isFailure ? worded.text : nil
    }

    // MARK: - What just happened

    /// The calls made from here, for the athletes who left the queue, and the way back from « Traité ».
    @ViewBuilder private func outcome(_ queue: CoachQueue) -> some View {
        let waiting = Set(model.digest.value?.decisions.map(\.athleteUserID) ?? [])
        ForEach(model.notes.filter { !waiting.contains($0.athleteUserID) }, id: \.athleteUserID) { record in
            let worded = CoachWording.note(record.note)
            StatusLine(worded.text, tone: worded.isFailure ? .error : .success)
        }
        if let handled = roster.handled {
            HStack(spacing: BorealTokens.Spacing.small) {
                StatusLine(
                    [handled.name, String(localized: L10n.CoachHome.Action.treated)]
                        .joined(separator: ComponentMetrics.inlineSeparator), tone: .success)
                Spacer()
                Button(String(localized: L10n.CoachHome.Action.undo)) {
                    Task { await roster.undoHandled() }
                }
                .buttonStyle(BorealPillButtonStyle(.neutral))
                .environment(\.isEnabled, !roster.marking.contains(handled.userID))
            }
            if roster.markFailure == .undoing(athleteUserID: handled.userID) {
                StatusLine(String(localized: L10n.CoachHome.Action.undoFailed), tone: .error)
            }
        }
    }

    private func checkIns(_ tally: CheckInTally) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SectionHeader(String(localized: L10n.Companion.Coach.Today.checkIns))
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: CoachWording.tally(tally))
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                Text(verbatim: CoachWording.waiting(tally))
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            .padding(.horizontal, BorealTokens.Spacing.extraSmall)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - What could not be read

    private var digestFailure: some View {
        ContentState(
            .failure, symbol: "exclamationmark.bubble", title: String(localized: L10n.Companion.Coach.Today.loadFailed)
        ) {
            Button(String(localized: L10n.Common.retry)) {
                Task { await model.load() }
            }
            .buttonStyle(BorealPillButtonStyle(.filled))
        }
    }

    /// The pages of the roster still to come: being read, or the one that failed with the way to read it.
    @ViewBuilder private var rest: some View {
        if roster.isLoadingMore {
            ProgressView().frame(maxWidth: .infinity)
        } else if let failure = roster.moreError {
            StatusLine(
                String(localized: failure.apiError?.failureMessage ?? L10n.Companion.Coach.Athletes.loadFailed),
                tone: .error)
            Button(String(localized: L10n.Companion.Coach.Athletes.loadMore)) {
                Task { await roster.loadRest() }
            }
            .buttonStyle(BorealPillButtonStyle(.neutral))
        }
    }

    // MARK: - Faces

    private func face(_ item: CoachQueueItem) -> CoachFace {
        let mark: CoachFace.Mark = item.alert != nil ? .alert : item.decision != nil ? .decision : .reason
        let detail =
            item.alert?.report ?? item.decision?.dates.first.map(CoachWording.proposal)
            ?? item.reasons.first.flatMap(CoachReasonWording.reason) ?? ""
        return CoachFace(
            id: item.id, name: item.name, mark: mark, detail: detail, hasUnread: unread.groupID(of: item.id) != nil)
    }

    private func face(_ athlete: RosterAthlete) -> CoachFace {
        CoachFace(
            id: athlete.userID, name: athlete.name, mark: .calm,
            detail: String(localized: L10n.Companion.Coach.Today.doingFine),
            hasUnread: unread.groupID(of: athlete.userID) != nil)
    }
}
