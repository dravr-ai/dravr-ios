// ABOUTME: Which agent leads the reader's own thread, for the line under its title, and the message that asks to change it.
// ABOUTME: Read when the header shows, then once after a turn or a return to the app, never on a timer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Observation

/// The agent that leads the reader's own thread.
///
/// The person switches it from the thread itself (`/agent add`, the "Change agent" card, a tapped
/// offer), and no turn's answer says that it did. So the ``ThreadStore`` that holds the lead has it
/// read again once each time a turn ends, and when the person returns to the app, where another
/// client may have switched it. Nothing is read until a header asks with ``show()``: the coach's
/// page « Moi » draws the same thread without one.
///
/// ```swift
/// let store = ThreadStore(
///     conversationID: address.conversationID, groupID: address.groupID,
///     lead: ThreadLead(address: address, service: service), service: service)
/// .task { await store.lead?.show() }
/// ```
@MainActor
@Observable
public final class ThreadLead {
    /// The message that asks the server for its "Change agent" card. No model answers it.
    public nonisolated static let changeRequest = "/agent"

    /// The leading agent's title, in the reader's language; `nil` when the server names none.
    public private(set) var name: String?

    private let conversationID: String
    private let service: any ChatService
    private var isShown = false
    /// Counts the reads started.
    private var started = 0
    /// The newest read that answered: an answer to one that began before it is dropped, so it does
    /// not bring back the name from before a switch. A read that failed drops none.
    private var answered = 0

    /// The lead of the thread at `address`, known at first by the title the address carries; `nil`
    /// for a thread that is not the reader's own, whose header names its agent another way.
    public init?(address: ThreadAddress, service: any ChatService) {
        guard address.isCallersOwn else {
            return nil
        }
        self.conversationID = address.conversationID
        self.service = service
        self.name = address.agentTitle
    }

    /// Reads who leads, for a header now on screen, and keeps it current from then on. The title
    /// the address carries may be missing (a topic just opened) or older than a switch made in
    /// this thread before the person left it.
    public func show() async {
        isShown = true
        await refresh()
    }

    /// Reads who leads again. A read that fails, or that answers another thread than this one,
    /// keeps the last name.
    func refresh() async {
        guard isShown else {
            return
        }
        started += 1
        let ticket = started
        do {
            let thread = try await service.personalThread()
            guard ticket > answered else {
                return
            }
            answered = ticket
            guard let thread, thread.conversation.id == conversationID else {
                return
            }
            name = thread.agentTitle
        } catch {
            // The header only names the agent: the thread is as usable under the last name read,
            // and the next turn reads again.
            return
        }
    }
}
