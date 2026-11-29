// ABOUTME: The signed-in app: home is the one thread, or the list of threads when there are several, Today one tap away.
// ABOUTME: Holds the person's home and plan stores; settings open from the avatar, Today from the strip and the plan button.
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

/// What the shell presents over home.
enum ShellSheet: String, Identifiable {
    /// Profile and settings, behind the avatar.
    case settings
    /// Today and the week, behind the strip and the plan button.
    case today

    var id: String { rawValue }
}

/// The shell. It follows the design's adaptive rule: one thread is the root itself, with no
/// list and no tab bar; several make the list of threads the root, and a thread is pushed from it.
struct SignedInShell: View {
    let app: AppModel
    let user: UserInfo
    @State private var home: HomeStore
    @State private var plan: PlanStore
    @State private var sheet: ShellSheet?
    /// The threads pushed over home: one opened from the list, or the one a turn moved the person to.
    @State private var path: [ThreadAddress] = []
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppModel, user: UserInfo) {
        self.app = app
        self.user = user
        _home = State(initialValue: app.makeHomeStore())
        _plan = State(initialValue: app.makePlanStore())
    }

    var body: some View {
        NavigationStack(path: $path) {
            root
                .toolbar { profileItem }
                .navigationDestination(for: ThreadAddress.self) { address in
                    ThreadHost(app: app, address: address, strip: strip, follow: follow)
                        .toolbar { planItem }
                        .id(address.id)
                }
        }
        .task { await home.load() }
        .task { await plan.load() }
        .task(id: plan.timeZone) { await plan.followMidnight() }
        .task { await plan.follow(Self.planTriggers) }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                return
            }
            Task { await home.refresh() }
        }
        .sheet(item: $sheet) { presented in
            switch presented {
            case .settings:
                SettingsScreen(email: user.email, version: app.version) {
                    sheet = nil
                    Task { await app.session.signOut() }
                }
            case .today:
                TodaySheet(store: plan)
            }
        }
    }

    @ViewBuilder private var root: some View {
        switch home.state {
        case .idle, .loading:
            LoadingState(String(localized: L10n.Common.loading))
                .background(BorealTokens.Colors.surface)
        case .failed:
            ContentState(
                .failure, symbol: "exclamationmark.bubble", title: String(localized: L10n.Companion.Rooms.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await home.load() }
                }
            }
            .background(BorealTokens.Colors.surface)
        case .loaded(.thread(let address)):
            ThreadHost(app: app, address: address, strip: strip, follow: follow)
                .toolbar { planItem }
                .id(address.id)
        case .loaded(.threads(let threads)):
            RoomsScreen(threads: threads, refreshError: home.refreshError) { await home.refresh() }
                .safeAreaInset(edge: .bottom) { stripDock }
        }
    }

    /// Opens the conversation a turn moved the person to (`/reset`, a group created) in place of
    /// the thread it ran in: home is read again, and the new thread becomes the root when home is
    /// that one thread, else the one thread pushed over the list.
    private func follow(_ conversationID: String) {
        Task {
            guard let address = await home.follow(rotationTo: conversationID) else {
                path = []
                return
            }
            if case .loaded(.thread(let root)) = home.state, root.id == address.id {
                path = []
            } else {
                path = [address]
            }
        }
    }

    /// The Today strip, which opens the Today sheet.
    private var strip: TodayStripButton {
        TodayStripButton(store: plan) { sheet = .today }
    }

    /// The strip on its own at the foot of a screen with no composer.
    private var stripDock: some View {
        strip
            .padding(.horizontal, BorealTokens.Spacing.smMd)
            .padding(.bottom, BorealTokens.Spacing.small)
    }

    /// The avatar at the leading edge of home, which opens profile and settings.
    @ToolbarContentBuilder private var profileItem: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                sheet = .settings
            } label: {
                Text(verbatim: Self.initial(of: user))
                    .borealText(.subheadline)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            .accessibilityLabel(Text(L10n.Companion.Rooms.openProfile))
        }
    }

    /// The plan button at the trailing edge of the one thread, which opens Today and the week.
    @ToolbarContentBuilder private var planItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                sheet = .today
            } label: {
                Image(systemName: "calendar")
            }
            .accessibilityLabel(Text(L10n.Companion.Thread.openPlan))
        }
    }

    /// When a held today can have gone stale besides the athlete's midnight, which the store
    /// waits for itself: the app coming back to the foreground after time spent suspended.
    private static let planTriggers: [Notification.Name] = [UIApplication.willEnterForegroundNotification]

    /// The letter the avatar shows: the first of the person's name, else of their email.
    private static func initial(of user: UserInfo) -> String {
        let name = user.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? user.email
        return name.first.map { String($0).uppercased() } ?? ""
    }
}

/// One thread on screen: makes its store, and its group's model when it is a room, once, and
/// draws it with the strip in its dock. A turn that moved the person to another conversation is
/// handed to `follow`, which opens it in this thread's place.
struct ThreadHost: View {
    @State private var store: ThreadStore
    @State private var group: RoomGroupModel?
    private let address: ThreadAddress
    private let strip: TodayStripButton
    private let follow: (_ conversationID: String) -> Void

    init(
        app: AppModel, address: ThreadAddress, strip: TodayStripButton,
        follow: @escaping (_ conversationID: String) -> Void
    ) {
        _store = State(initialValue: app.makeThreadStore(for: address))
        _group = State(initialValue: address.groupID.map { app.makeRoomGroupModel(groupID: $0) })
        self.address = address
        self.strip = strip
        self.follow = follow
    }

    var body: some View {
        ThreadScreen(store: store, group: group, address: address) { strip }
            .onChange(of: store.rotatedToConversationID) { _, rotated in
                guard let rotated, rotated != address.conversationID else {
                    return
                }
                follow(rotated)
            }
    }
}
