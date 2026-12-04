// ABOUTME: An athlete's room as the coach opens it: the room of that one athlete with the private lane, or the coach's own thread.
// ABOUTME: Opens it through AthleteRoomModel, then draws ThreadScreen over a store bound to the lane, with the draft card.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrChat
import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// One athlete the coach opened, a navigation value.
struct CoachAthlete: Hashable {
    /// The athlete.
    let userID: String
    /// Their roster name.
    let name: String
    /// The coach's groups they belong to, in roster order; empty when the roster read so far does
    /// not list them, and the conversation list then says where they are.
    let groupIDs: [String]
    /// The room `GET /api/coach/unread` named for them when they were opened, which opens first
    /// even when the coach never opened it; `nil` when the server counted nothing unread for them.
    let unreadGroupID: String?
}

/// Opens the athlete's thread, then shows it.
struct AthleteRoomScreen: View {
    let app: AppModel
    @State private var room: AthleteRoomModel

    init(app: AppModel, athlete: CoachAthlete) {
        self.app = app
        _room = State(initialValue: app.makeAthleteRoomModel(for: athlete))
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BorealTokens.Colors.surface)
            // The room is the canvas's full-height thread: the tabs step aside while it is open.
            .toolbar(.hidden, for: .tabBar)
            .task { await room.open() }
    }

    @ViewBuilder private var content: some View {
        switch room.state {
        case .idle, .loading:
            LoadingState(String(localized: L10n.Common.loading))
        case .failed, .notInCoachGroups:
            ContentState(
                .failure, symbol: "exclamationmark.bubble",
                title: String(localized: L10n.Companion.Coach.Room.openFailed(name: room.athleteName))
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await room.open() }
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
        case .opened(let opening):
            OpenedAthleteRoom(app: app, opening: opening, athleteName: room.athleteName)
                .id(opening.address.id)
        }
    }
}

/// The opened thread: its store, made once with the lane, and its group when it is a room.
private struct OpenedAthleteRoom: View {
    let opening: AthleteRoomOpening
    let athleteName: String
    @State private var store: ThreadStore
    @State private var group: RoomGroupModel?
    @State private var planDraft: PlanDraftModel

    init(app: AppModel, opening: AthleteRoomOpening, athleteName: String) {
        self.opening = opening
        self.athleteName = athleteName
        _store = State(initialValue: app.makeThreadStore(for: opening.address, lane: opening.lane))
        _group = State(initialValue: opening.address.groupID.map { app.makeRoomGroupModel(groupID: $0) })
        _planDraft = State(initialValue: app.makePlanDraftModel())
    }

    var body: some View {
        ThreadScreen(
            store: store, group: group, address: opening.address,
            workThreadAthlete: opening.isWorkThread ? athleteName : nil, planDraft: planDraft
        ) {
            EmptyView()
        }
    }
}
