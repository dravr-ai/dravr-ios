// ABOUTME: The one sheet the signed-in root presents: the legal notice first, then what the shell asked for, in order.
// ABOUTME: An open sheet is never replaced; what arrives under it waits, and a request is never dropped for a busy screen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// A sheet the signed-in root presents.
public enum RootSheet<Requested: Identifiable & Equatable & Sendable>: Identifiable, Equatable, Sendable
where Requested.ID == String {
    /// The notice period's accept prompt, for the status it is due for.
    case legalNotice(LegalStatus)
    /// A sheet the shell asked for: a notification's check-in, Settings, Today.
    case requested(Requested)

    /// One id for the notice whatever versions it names, so new versions redraw it in place.
    public var id: String {
        switch self {
        case .legalNotice: "legalNotice"
        case .requested(let sheet): "requested-" + sheet.id
        }
    }
}

/// The root's sheets, presented one at a time.
///
/// The blocking legal gate is not a sheet: it replaces the product, so nothing here shows under
/// it, and a request made then waits in the app until the product opens. Over the product, the
/// notice period's prompt comes before any sheet the shell asked for. A sheet already open stays
/// open: a notice that falls due under it, or a request made while it is up, waits until it
/// closes, so a half-written check-in is never taken away and a check-in asked for under the
/// notice is never lost.
///
/// ```swift
/// @State private var sheets = RootSheets<ShellSheet>(for: user, check: session.sessionChecks)
/// sheets.update(for: user, check: session.sessionChecks)   // at each later check
/// sheets.request(.checkIn)                                  // a notification asked for it
/// content.sheet(item: presented) { sheet in SheetView(sheet) { sheets.close(sheet) } }
/// ```
public struct RootSheets<Requested: Identifiable & Equatable & Sendable>: Sendable
where Requested.ID == String {
    /// The sheet on screen, if any.
    public private(set) var presented: RootSheet<Requested>?
    /// The requests waiting for the sheet on screen to close, oldest first.
    private(set) var waiting: [Requested] = []
    /// Whether the notice was closed at the current session check.
    private var notice = LegalNotice()
    /// The status the notice is due for at the current session check, if it is.
    private var due: LegalStatus?
    /// The session check ``update(for:check:)`` last read.
    private var check = 0

    /// Creates the state of a root with nothing on screen and nothing waiting.
    init() {}

    /// Creates the state of a root that opens for `user` at session check `check`: the notice is
    /// already on screen when it is due, so a request made as the root first appears waits for it.
    public init(for user: UserInfo, check: Int) {
        update(for: user, check: check)
    }

    /// Reads whether the notice is due for `user` at session check `check`, and presents it when
    /// nothing is on screen. A notice on screen follows the versions it is due for, and goes when
    /// it is no longer due (the versions were accepted).
    public mutating func update(for user: UserInfo, check: Int) {
        self.check = check
        due = notice.due(for: user, check: check)
        if case .legalNotice = presented {
            presented = due.map(RootSheet.legalNotice)
        }
        advance()
    }

    /// Asks for `sheet`: presented now when nothing is on screen and no notice is due, else after
    /// what comes before it. Asking again for a sheet on screen or waiting changes nothing.
    public mutating func request(_ sheet: Requested) {
        guard presented?.id != RootSheet<Requested>.requested(sheet).id, !waiting.contains(where: { $0.id == sheet.id })
        else {
            return
        }
        waiting.append(sheet)
        advance()
    }

    /// Asks for `sheet` in place of every sheet the shell asked for before, as a notification or a
    /// link does: a requested sheet on screen closes and what waited goes, then `sheet` opens, or
    /// waits for the notice, which stays. A sheet with `sheet`'s id already on screen stays open,
    /// and takes `sheet`'s value: a link opened again reaches the sheet it opened, which restarts.
    public mutating func replaceRequests(with sheet: Requested) {
        guard presented?.id != RootSheet<Requested>.requested(sheet).id else {
            waiting = []
            presented = .requested(sheet)
            return
        }
        withdrawRequests()
        request(sheet)
    }

    /// Closes what the shell asked for, as a notification that opens somewhere else does: the
    /// requested sheet on screen closes and what waited goes, so nothing opens over where the
    /// person went. The notice is not closed by it: on screen or due, it stays.
    public mutating func withdrawRequests() {
        waiting = []
        if case .requested = presented {
            presented = nil
        }
        advance()
    }

    /// Records that `sheet` closed, by its own button or a swipe, and presents what comes next.
    /// Closing the notice lasts until the next session check. A sheet that is not the one on
    /// screen closes nothing.
    public mutating func close(_ sheet: RootSheet<Requested>) {
        guard let presented, presented.id == sheet.id else {
            return
        }
        if case .legalNotice = presented {
            notice.dismiss(at: check)
            due = nil
        }
        self.presented = nil
        advance()
    }

    /// Presents the next sheet when none is on screen: the due notice, else the oldest request.
    private mutating func advance() {
        guard presented == nil else {
            return
        }
        if let due {
            presented = .legalNotice(due)
        } else if !waiting.isEmpty {
            presented = .requested(waiting.removeFirst())
        }
    }
}
