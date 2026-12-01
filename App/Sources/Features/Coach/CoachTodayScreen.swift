// ABOUTME: The coach's Aujourd'hui: who needs them now, the proposals due before 15 h with Valider / Garder, then check-ins.
// ABOUTME: Drawn from the morning digest as it stands; a decision publishes the digest the server answers with.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The coach's day, in the canvas's order: urgent first, then decisions, then who has not answered.
struct CoachTodayScreen: View {
    let model: CoachTodayModel
    /// Opens an athlete's room, by their id and name.
    let open: (_ athleteUserID: String, _ name: String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BorealTokens.Colors.surface)
            .navigationTitle(Text(L10n.Companion.Coach.tabToday))
            // The bar cuts a subtitle short at the accessibility sizes; there it heads the content.
            .navigationSubtitle(dynamicTypeSize.isAccessibilitySize ? "" : subtitle)
            .navigationBarTitleDisplayMode(.large)
    }

    @ViewBuilder private var content: some View {
        if let digest = model.digest.value {
            if digest.checkIns.sharing == 0, digest.decisions.isEmpty {
                ContentState(
                    .empty, symbol: "person.2", title: String(localized: L10n.Companion.Coach.Today.empty))
            } else {
                ScrollView {
                    sections(digest)
                        .padding(.horizontal, BorealTokens.Spacing.medium)
                        .padding(.bottom, BorealTokens.Spacing.large)
                }
                .refreshable { await model.load() }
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
            if dynamicTypeSize.isAccessibilitySize {
                Text(verbatim: subtitle)
                    .borealText(.subheadline)
                    .foregroundStyle(BorealTokens.Colors.outline)
            }
            if !digest.checkIns.alerted.isEmpty {
                section(String(localized: L10n.Companion.Coach.Today.now)) {
                    ForEach(digest.checkIns.alerted) { athlete in
                        AlertedAthleteRow(name: athlete.name) { open(athlete.athleteUserID, athlete.name) }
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

    private var subtitle: String {
        guard let digest = model.digest.value else {
            return ""
        }
        return CoachWording.subtitle(day: .now, sharing: digest.checkIns.sharing)
    }
}
