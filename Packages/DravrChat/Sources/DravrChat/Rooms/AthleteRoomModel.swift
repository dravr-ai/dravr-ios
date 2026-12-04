// ABOUTME: Opens the thread a coach reaches from an athlete: reads the coach's conversations, then follows AthleteRoomRoute.
// ABOUTME: A room of one athlete opens with its private lane, the unread one first; otherwise the coach's own thread opens.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// The thread a coach's tap on an athlete opened.
public struct AthleteRoomOpening: Equatable, Sendable {
    /// The thread to open.
    public let address: ThreadAddress
    /// The private lane, when the thread is the room of that one athlete.
    public let lane: PrivateLane?

    /// Whether the thread is the coach's own about the athlete, which the athlete never reads:
    /// every row of it is private.
    public var isWorkThread: Bool {
        lane == nil
    }
}

/// Opens the thread behind one athlete of the coach's roster.
///
/// ```swift
/// @State private var room = AthleteRoomModel(athleteUserID: id, athleteName: name, groupIDs: groups, service: chat)
/// .task { await room.open() }
/// if case .opened(let opening) = room.state { ThreadScreen(...) }
/// ```
@MainActor
@Observable
public final class AthleteRoomModel {
    /// Where opening stands.
    public enum State: Equatable, Sendable {
        /// Nothing has been asked.
        case idle
        /// The conversations are being read, or the work thread opened.
        case loading
        /// The thread to show.
        case opened(AthleteRoomOpening)
        /// The athlete's thread could not be reached; ``open()`` asks again.
        case failed(APIError)
        /// The coach's conversations place the athlete in none of the coach's groups, so there is
        /// no room or thread to open: the server no longer holds them in one. ``open()`` asks again.
        case notInCoachGroups
    }

    /// The athlete.
    public let athleteUserID: String
    /// The athlete's name.
    public let athleteName: String
    /// Where opening stands.
    public private(set) var state = State.idle

    private let groupIDs: [String]
    private let unreadGroupID: String?
    private let service: any ChatService

    /// Creates the model.
    ///
    /// - Parameters:
    ///   - athleteUserID: the athlete.
    ///   - athleteName: their roster name.
    ///   - groupIDs: the coach's groups the athlete belongs to, in roster order.
    ///   - unreadGroupID: the room `GET /api/coach/unread` names for the athlete, which opens
    ///     first, even when the coach holds no copy of it yet (``AthleteRoomRoute/unopenedRoom(groupID:lane:)``).
    ///   - service: the chat routes.
    public init(
        athleteUserID: String, athleteName: String, groupIDs: [String], unreadGroupID: String? = nil,
        service: any ChatService
    ) {
        self.athleteUserID = athleteUserID
        self.athleteName = athleteName
        self.groupIDs = groupIDs
        self.unreadGroupID = unreadGroupID
        self.service = service
    }

    /// Opens the athlete's thread. Does nothing once it is open or while it opens.
    public func open() async {
        switch state {
        case .loading, .opened:
            return
        case .idle, .failed, .notInCoachGroups:
            break
        }
        state = .loading
        do {
            let list = try await conversations()
            guard
                let route = AthleteRoomRoute.of(
                    athleteUserID: athleteUserID, athleteName: athleteName, groupIDs: groupIDs,
                    unreadGroupID: unreadGroupID, in: list)
            else {
                // The roster lists every athlete under at least one group, so an athlete with
                // none is one the server no longer holds in the coach's groups.
                state = .notInCoachGroups
                return
            }
            switch route {
            case .room(let summary, let lane):
                state = .opened(AthleteRoomOpening(address: ThreadAddress(summary), lane: lane))
            case .unopenedRoom(let groupID, let lane):
                let room = try await service.roomConversation(groupID: groupID)
                state = .opened(AthleteRoomOpening(address: ThreadAddress(room), lane: lane))
            case .workThread(let groupID):
                let thread = try await service.athleteThread(athleteUserID: athleteUserID, groupID: groupID)
                state = .opened(
                    AthleteRoomOpening(
                        address: ThreadAddress(
                            conversationID: thread.id, groupID: nil, title: thread.subjectDisplayName ?? thread.title,
                            agentTitle: nil, isPersonal: false, isOutsideApp: false),
                        lane: nil))
            }
        } catch {
            state = error == .transport(.cancelled) ? .idle : .failed(error)
        }
    }

    /// Every conversation the coach is in, page after page.
    private func conversations() async throws(APIError) -> [ConversationSummary] {
        var rows: [ConversationSummary] = []
        while true {
            let page = try await service.conversations(limit: ConversationList.largestPage, offset: rows.count)
            rows += page.conversations
            if page.conversations.isEmpty || rows.count >= page.total {
                return rows
            }
        }
    }
}
