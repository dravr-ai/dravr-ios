// ABOUTME: The observable coach relationship of one group, and the invite the server holds for the account.
// ABOUTME: It shows who coaches the person, what the coach may see and read, and writes the sharing and consents.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What a "my coach" screen renders from, for one group.
///
/// ```swift
/// @State private var coach = CoachRelationshipModel(session: session, groupID: room.groupID)
/// ...
/// .task { await coach.load() }
/// Button(...) { Task { await coach.setCoachConsent(.missedSessionCheck(true)) } }
///     .environment(\.isEnabled, !coach.answering.isSaving)
/// ```
@MainActor
@Observable
public final class CoachRelationshipModel {
    /// The group this model reads.
    public let groupID: String
    /// The group's coach, the person's sharing and their consents.
    public private(set) var relationship = Loadable<CoachRelationship>()
    /// The person's record of the coach's reads.
    public private(set) var reads = Loadable<CoachReads>()
    /// A write in flight (a notice's answer or a switch), or why the last one failed. One at a
    /// time: while one is in flight every notice's buttons and every switch the screen writes are
    /// disabled. The web disables only the controls of the route being written; one flag for both
    /// routes is stricter, and keeps two answers from racing the reload that follows each.
    public private(set) var answering = SaveState()
    /// What the last stored write changed, for the one-time line that confirms it (the web's
    /// toast); `nil` once another write starts or the relationship is read again.
    public private(set) var confirmation: CoachWriteConfirmation?
    /// Whether the notices shown may be stale: a write was stored but the read after it failed,
    /// so the `*_notice_due` flags held are from before an answer that can end other notices
    /// (stopping sharing ends every one). Cleared by the next read that succeeds.
    private var noticesUnread = false

    private let endpoints: CoachEndpoints

    /// Creates the model for one group over the signed-in session.
    public init(session: SessionManager, groupID: String) {
        self.groupID = groupID
        self.endpoints = CoachEndpoints(session: session)
    }

    /// Loads the relationship. Call it again to refresh: a refresh ends the line confirming the
    /// last write, and one that succeeds ends the line of a write that failed before it.
    public func load() async {
        confirmation = nil
        await reload()
    }

    /// The one-time notices the server owes, in the web's order: none while the read after a
    /// stored write has failed, because the flags held then predate that write. The failed read
    /// is `relationship.error`, beside the relationship still shown.
    public var dueNotices: [CoachNotice] {
        guard !noticesUnread, let relationship = relationship.value else {
            return []
        }
        return relationship.dueNotices
    }

    /// Reads the relationship again. Returns whether the read landed.
    @discardableResult
    private func reload() async -> Bool {
        let ticket = relationship.begin()
        do {
            let group = try await endpoints.group(groupID)
            let sharing = try await endpoints.coachSharing(in: groupID)
            let consents = try await endpoints.coachConsents(in: groupID)
            relationship.succeed(CoachRelationship(group: group, sharing: sharing, consents: consents), for: ticket)
            answering.forgetFailure()
            noticesUnread = false
            return true
        } catch {
            relationship.fail(error, for: ticket)
            return false
        }
    }

    /// Starts or stops sharing the person's training with the coach: the coach sharing switch,
    /// and the answer to the notice of the coach's AI tools. Stopping ends the coach's access and
    /// their tools' alike. Returns whether the server stored it.
    @discardableResult
    public func setCoachSharing(_ consent: Bool) async -> Bool {
        guard answering.begin() else {
            return false
        }
        confirmation = nil
        do {
            let sharing = try await endpoints.setCoachSharing(consent, in: groupID)
            relationship.store { $0 = CoachRelationship(group: $0.group, sharing: sharing, consents: $0.consents) }
        } catch {
            answering.fail(error)
            return false
        }
        return await settle(confirming: consent ? .sharingOn : .sharingOff)
    }

    /// Sends one answer about what the coach may do: a consent switch, or a notice's answer.
    /// Returns whether the server stored it.
    @discardableResult
    public func setCoachConsent(_ answer: CoachConsentAnswer) async -> Bool {
        guard answering.begin() else {
            return false
        }
        confirmation = nil
        do {
            let consents = try await endpoints.setCoachConsent(answer, in: groupID)
            relationship.store { $0 = CoachRelationship(group: $0.group, sharing: $0.sharing, consents: consents) }
        } catch {
            answering.fail(error)
            return false
        }
        return await settle(confirming: .consentsSaved)
    }

    /// Answers the notice that AI tools the coach connects to Dravr read the person by name: keep
    /// sharing (`true`) or stop (`false`), coach sharing's own write.
    @discardableResult
    public func answerAssistantNotice(keepSharing: Bool) async -> Bool {
        await setCoachSharing(keepSharing)
    }

    /// Answers the notice that the coach is told of the planned sessions the person missed: keep
    /// the check on (`true`) or turn it off (`false`). Returns whether the server stored it.
    @discardableResult
    public func answerMissedSessionNotice(keepOn: Bool) async -> Bool {
        await setCoachConsent(.missedSessionCheck(keepOn))
    }

    /// Answers the question whether the coach may be told of a break unusual for the person: turn
    /// it on (`true`) or not now (`false`). Returns whether the server stored it.
    @discardableResult
    public func answerRoutineDetectionNotice(turnOn: Bool) async -> Bool {
        await setCoachConsent(.routineDetection(turnOn))
    }

    /// Loads the person's record of the coach's reads. Call it again to refresh.
    public func loadReads(limit: Int? = nil) async {
        let ticket = reads.begin()
        do {
            reads.succeed(try await endpoints.coachReads(in: groupID, limit: limit), for: ticket)
        } catch {
            reads.fail(error, for: ticket)
        }
    }

    /// Ends a stored write. Its own answer already cleared its notice; the whole relationship is
    /// read again, because one answer can change another's due (stopping sharing ends every
    /// notice), and the controls stay disabled until that read lands, so no answer is given
    /// against a notice the server no longer owes. The write is stored and confirmed even when that
    /// read fails; the notices are then hidden (``dueNotices``) until a read lands, and the failed
    /// read is `relationship.error`. A read superseded by a newer load leaves the notices to that
    /// load: hidden while it is in flight, then shown or held back by its own answer; one that
    /// already landed is not undone. A cancelled read leaves no failure to show, so it hides nothing.
    private func settle(confirming stored: CoachWriteConfirmation) async -> Bool {
        if !(await reload()), relationship.error != nil || relationship.isLoading {
            noticesUnread = true
        }
        answering.succeed()
        confirmation = stored
        return true
    }
}

/// What a stored write of the coach relationship changed, as the line confirming it says.
public enum CoachWriteConfirmation: Equatable, Sendable {
    /// The person shares their training with the coach again, or kept sharing.
    case sharingOn
    /// The person stopped sharing with the coach.
    case sharingOff
    /// One thing the coach may do was answered.
    case consentsSaved
}

/// The group invite the server holds for the signed-in account, for the screen that offers to
/// join it.
@MainActor
@Observable
public final class HeldInviteModel {
    /// The held invite. A loaded value whose `held` is `nil` means the server holds none.
    public private(set) var invite = Loadable<HeldInvite>()

    private let endpoints: CoachEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = CoachEndpoints(session: session)
    }

    /// Loads the held invite. Call it again to refresh.
    public func load() async {
        let ticket = invite.begin()
        do {
            invite.succeed(try await endpoints.heldInvite(), for: ticket)
        } catch {
            invite.fail(error, for: ticket)
        }
    }
}
