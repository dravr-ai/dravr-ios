// ABOUTME: Puts one thread on screen: makes its store, and its group's when it is a room, once, and follows a turn that moves it.
// ABOUTME: Shared by the athlete's shell, which names the thread in the bar, and the coach's page « Moi », whose bar names the pages.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrChat
import SwiftUI

/// One thread on screen: makes its store, and its group's model when it is a room, once, and
/// draws it with the strip in its dock. A turn that moved the person to another conversation is
/// handed to `follow`, which opens it in this thread's place.
struct ThreadHost: View {
    @State private var store: ThreadStore
    @State private var group: RoomGroupModel?
    private let address: ThreadAddress
    private let strip: TodayStripButton?
    private let showsTitle: Bool
    private let follow: (_ conversationID: String) -> Void

    /// Hosts the thread at `address`. `strip` is `nil` for a person with no training of their own to
    /// show; `showsTitle` is false where the bar's centre belongs to the screen around the thread.
    init(
        app: AppModel, address: ThreadAddress, strip: TodayStripButton?, showsTitle: Bool = true,
        follow: @escaping (_ conversationID: String) -> Void
    ) {
        _store = State(initialValue: app.makeThreadStore(for: address))
        _group = State(initialValue: address.groupID.map { app.makeRoomGroupModel(groupID: $0) })
        self.address = address
        self.strip = strip
        self.showsTitle = showsTitle
        self.follow = follow
    }

    var body: some View {
        ThreadScreen(store: store, group: group, address: address, showsTitle: showsTitle) { strip }
            .onChange(of: store.rotatedToConversationID) { _, rotated in
                guard let rotated, rotated != address.conversationID else {
                    return
                }
                follow(rotated)
            }
    }
}
