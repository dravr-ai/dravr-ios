// ABOUTME: A room's title at the top of its thread: its initials, its name, and its coach and agent or its size.
// ABOUTME: Drawn in the bar's principal place, where the system gives it its glass; the thread hands it the group and agent.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The header of a room's thread.
struct RoomHeader: View {
    let address: ThreadAddress
    /// The room's group, once the thread has read it.
    let group: CoachedGroup?
    /// The name the room's agent goes by, the same one every reply of the thread is signed with.
    let agentName: String
    /// The size of the room's roster, as the thread's last read of the transcript holds it.
    let memberCount: Int

    var body: some View {
        RoomTitle(name: name, subtitle: subtitle, avatar: avatar, shape: .roundedSquare)
    }

    private var name: String {
        let title = address.title.isEmpty ? group?.name ?? "" : address.title
        return title.isEmpty ? String(localized: L10n.Chat.untitledChat) : title
    }

    private var avatar: BorealAvatar.Content {
        let initials = RoomInitials.of(name)
        return initials.isEmpty ? .symbol("person.2.fill") : .initials(initials)
    }

    /// The room's voices or its size; a room always has a line, so this is `nil` for no room.
    private var subtitle: String? {
        ThreadSubtitle(
            address: address, agentName: agentName, memberCount: memberCount, coachName: group?.coachDisplayName
        ).map(ThreadWording.subtitle)
    }
}

#Preview("Room header") {
    RoomHeader(
        address: ThreadAddress(
            conversationID: "preview", groupID: "preview-group", title: "Club du samedi", agentTitle: nil,
            isPersonal: false, isOutsideApp: false),
        group: nil, agentName: "Dravr", memberCount: 6
    )
    .padding()
}
