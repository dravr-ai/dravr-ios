// ABOUTME: The coach's Aujourd'hui: who needs them now, the proposals due before 15 h with Valider / Garder, then check-ins.
// ABOUTME: Drawn from the morning digest as it stands; a decision publishes the digest the server answers with.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The coach's page « Athlètes »: their day, in the canvas's order (urgent first, then decisions,
/// then who has not answered), then every athlete. The page heads itself, because the bar over it
/// belongs to both of the coach's pages and stays still while they slide.
struct CoachTodayScreen: View {
    let model: CoachTodayModel
    let roster: CoachRosterModel
    let unread: CoachUnreadModel
    /// Opens an athlete's room, by their id and name.
    let open: (_ athleteUserID: String, _ name: String) -> Void
    /// Whether the digest has answered once, read or refused. The roster waits for it: drawn before, its
    /// rows would slide down under the coach's finger as the day arrived above them.
    @State private var dayAnswered = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
                heading
                day
                if dayAnswered {
                    CoachRosterSection(roster: roster, unread: unread) { open($0.userID, $0.name) }
                }
            }
            .padding(.horizontal, BorealTokens.Spacing.medium)
            .padding(.bottom, BorealTokens.Spacing.large)
        }
        .refreshable {
            async let digest: Void = model.load()
            async let athletes: Void = roster.load()
            async let words: Void = unread.load()
            _ = await (digest, athletes, words)
        }
        .background(BorealTokens.Colors.surface)
        .onChange(of: model.digest.value != nil || model.digest.error != nil, initial: true) { _, answered in
            if answered {
                dayAnswered = true
            }
        }
    }

    /// « Aujourd'hui », the date and how many athletes share.
    private var heading: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(L10n.Companion.Coach.tabToday)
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

    /// The digest. Its own failure and its emptiness leave the roster under it in reach.
    @ViewBuilder private var day: some View {
        if let digest = model.digest.value {
            if digest.checkIns.sharing == 0, digest.decisions.isEmpty {
                ContentState(
                    .empty, symbol: "person.2", title: String(localized: L10n.Companion.Coach.Today.empty))
            } else {
                sections(digest)
            }
        } else if model.digest.error != nil {
            ContentState(
                .failure, symbol: "exclamationmark.bubble",
                title: String(localized: L10n.Companion.Coach.Today.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await model.load() }
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
        } else {
            LoadingState(String(localized: L10n.Common.loading))
        }
    }

    private func sections(_ digest: CoachDigest) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
            if !digest.checkIns.alerted.isEmpty {
                section(String(localized: L10n.Companion.Coach.Today.now)) {
                    ForEach(digest.checkIns.alerted) { athlete in
                        AlertedAthleteRow(athlete: athlete) { open(athlete.athleteUserID, athlete.name) }
                    }
                }
            }
            decisions(digest)
            section(String(localized: L10n.Companion.Coach.Today.checkIns)) {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    Text(verbatim: CoachWording.tally(digest.checkIns))
                        .borealText(.callout)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                    Text(verbatim: CoachWording.waiting(digest.checkIns))
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
                .padding(.horizontal, BorealTokens.Spacing.extraSmall)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// The proposals, each with its two answers, then the calls already made and what silence does.
    @ViewBuilder private func decisions(_ digest: CoachDigest) -> some View {
        let decided = decidedNotes(digest)
        if digest.decisions.isEmpty, decided.isEmpty {
            if digest.checkIns.alerted.isEmpty {
                Text(L10n.Companion.Coach.Today.nothingWaits)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .padding(.horizontal, BorealTokens.Spacing.extraSmall)
            }
        } else {
            section(CoachWording.decisionsHeading(digest)) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(digest.decisions) { decision in
                        DecisionRow(
                            decision: decision, isDeciding: model.deciding.contains(decision.athleteUserID),
                            note: model.note(for: decision.athleteUserID)
                        ) { call in
                            Task { await model.decide(call, on: decision) }
                        }
                        Divider().overlay(BorealTokens.Colors.ghostBorderFaint)
                    }
                    ForEach(decided, id: \.athleteUserID) { record in
                        let worded = CoachWording.note(record.note)
                        StatusLine(worded.text, tone: worded.isFailure ? .error : .success)
                            .padding(.vertical, BorealTokens.Spacing.small)
                            .padding(.horizontal, BorealTokens.Spacing.extraSmall)
                    }
                    if let note = CoachWording.defaultNote(digest) {
                        Text(verbatim: note)
                            .borealText(.footnote)
                            .foregroundStyle(BorealTokens.Colors.outline)
                            .padding(.top, BorealTokens.Spacing.small)
                            .padding(.horizontal, BorealTokens.Spacing.extraSmall)
                    }
                }
            }
        }
    }

    /// The calls made from here on proposals that have since left the digest: the confirmation
    /// stays in place of the row that went.
    private func decidedNotes(_ digest: CoachDigest) -> [DecisionRecord] {
        let waiting = Set(digest.decisions.map(\.athleteUserID))
        return model.notes.filter { !waiting.contains($0.athleteUserID) }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SectionHeader(title)
            rows()
        }
    }
}
