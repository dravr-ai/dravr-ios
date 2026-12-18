// ABOUTME: The list of threads, home for a person in several: each room and the personal thread, newest activity first.
// ABOUTME: A row pushes its thread; the list is searched by name and last words, with the Today strip away while it is.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The threads, as `HomeStore` read them, over `strip` at the foot: the Today strip, which steps
/// aside while the person searches, so the field and the keyboard leave the results their room.
struct RoomsScreen<Strip: View>: View {
    let threads: [ConversationSummary]
    /// Why the last read after the first one failed; the threads shown are the ones read before.
    let refreshError: APIError?
    let refresh: () async -> Void
    @ViewBuilder let strip: Strip
    @State private var query = ""
    /// Whether the search field is open, from its first tap until it is cancelled.
    @State private var isSearching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many times the list came back on screen after its first appearance.
    @State private var returnCount = 0
    @State private var hasAppeared = false

    var body: some View {
        let shown = ThreadSearch.filter(threads, query: query, productName: String(localized: "brand.name"))
        List(shown) { summary in
            NavigationLink(value: ThreadAddress(summary)) {
                ThreadListRow(summary: summary)
            }
            // The row sets its own height, the canvas's 72 pt; the list adds only the side margins.
            .listRowInsets(
                EdgeInsets(
                    top: 0, leading: BorealTokens.Spacing.medium, bottom: 0, trailing: BorealTokens.Spacing.medium)
            )
            .listRowBackground(BorealTokens.Colors.surface)
            .listRowSeparatorTint(BorealTokens.Colors.ghostBorderFaint)
            // A hairline sits between two rows only, as the canvas draws it: none over the
            // first row and none under the last.
            .listRowSeparator(.hidden, edges: .top)
            .listRowSeparator(summary.id == shown.last?.id ? .hidden : .automatic, edges: .bottom)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(BorealTokens.Colors.surface)
        .overlay {
            if shown.isEmpty, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentState(
                    .empty, symbol: "magnifyingglass",
                    title: String(localized: L10n.Companion.Rooms.noResults(query: query)))
            }
        }
        .safeAreaInset(edge: .top) {
            if let refreshError {
                RefreshFailureBar(error: refreshError) {
                    Task { await refresh() }
                }
            }
        }
        .navigationTitle(Text(L10n.Companion.Rooms.title))
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $query, isPresented: $isSearching, prompt: Text(L10n.Common.search))
        // The system puts the field at the foot of the screen, under the Today strip; minimized, it
        // is a button there until it is tapped, so the strip and the field leave the rows their room.
        .searchToolbarBehavior(.minimize)
        .safeAreaInset(edge: .bottom) {
            if !isSearching {
                strip
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .animation(reduceMotion ? nil : .default, value: isSearching)
        .refreshable { await refresh() }
        .onAppear {
            // Coming back from a thread reads home again: reading the thread moved its read
            // marker, so the unread counts the list holds are stale. The first appearance follows
            // the shell's own first read and needs none.
            if hasAppeared {
                returnCount += 1
            }
            hasAppeared = true
        }
        // A task SwiftUI owns, so the read is cancelled when the list goes away (a sign-out, a
        // home that became one thread).
        .task(id: returnCount) {
            if returnCount > 0 {
                await refresh()
            }
        }
    }
}

/// One thread in the list: a room drawn by its initials on a rounded square, the personal thread
/// by the agent's mark on a circle, under the product's name its agent speaks as.
private struct ThreadListRow: View {
    let summary: ConversationSummary

    var body: some View {
        let address = ThreadAddress(summary)
        let name = address.name(productName: String(localized: "brand.name"))
        RoomRow(
            name: name.isEmpty ? String(localized: L10n.Chat.untitledChat) : name,
            avatar: Self.avatar(of: address),
            shape: address.isRoom ? .roundedSquare : .circle,
            preview: Self.preview(of: summary),
            time: summary.lastMessage.map { Self.time(of: $0.createdAt) },
            unreadCount: summary.unreadCount,
            unreadLabel: String(localized: L10n.Companion.Rooms.unread(count: summary.unreadCount)))
    }

    /// A room shows its initials; a name with no letter to take falls back to the group symbol.
    static func avatar(of address: ThreadAddress) -> BorealAvatar.Content {
        guard address.isRoom else {
            return .mark
        }
        let initials = RoomInitials.of(address.title)
        return initials.isEmpty ? .symbol("person.2.fill") : .initials(initials)
    }

    /// The last message, prefixed with who wrote it where the row's name does not say it
    /// (``PreviewAuthor``): the person, or a room's agent.
    private static func preview(of summary: ConversationSummary) -> String? {
        guard let last = summary.lastMessage, let author = PreviewAuthor(of: summary) else {
            return nil
        }
        switch author {
        case .reader:
            return String(localized: L10n.Companion.Rooms.previewOwn(preview: last.preview))
        case .agent(let name):
            return String(localized: L10n.Companion.Rooms.previewOther(name: name, preview: last.preview))
        case .unnamed:
            return last.preview
        }
    }

    /// Today's messages by their time, yesterday's by the word, older ones by their date.
    private static func time(of date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        if Calendar.current.isDateInYesterday(date) {
            return String(localized: L10n.Companion.Thread.dayYesterday)
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

#if DEBUG
    #Preview("Threads") {
        NavigationStack {
            RoomsScreen(
                threads: RoomPreviewSamples.threads, refreshError: nil, refresh: {},
                strip: {
                    TodayStrip(overline: "Today", title: "Threshold run", accessibilityLabel: "Today: Threshold run") {}
                        .padding(.horizontal, BorealTokens.Spacing.smMd)
                })
        }
    }

    #Preview("Threads, refresh failed") {
        NavigationStack {
            RoomsScreen(
                threads: RoomPreviewSamples.threads, refreshError: .transport(.offline), refresh: {},
                strip: { EmptyView() })
        }
    }
#endif
