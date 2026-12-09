// ABOUTME: The accept screen's box and its one write: the Terms, the Privacy Policy and the 16+ confirmation, in one act.
// ABOUTME: Posts the versions shown, records the answer on the session, reads the session again; a stale version re-reads it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// The body of `POST /api/user/legal-acceptance` (`LegalAcceptanceRequest` in dravr-platform
/// `crates/pierre-routes-auth/src/legal_acceptance.rs`, which flattens `LegalAcceptanceInput`).
struct LegalAcceptanceBody: Encodable, Equatable {
    /// The client an acceptance from this app is recorded as given in.
    static let surface = "ios"

    let termsVersion: String
    let privacyVersion: String
    /// The person ticked the box, which confirms the age; the button sends nothing otherwise.
    let age16Plus = true
    let surface = Self.surface
    /// The language the box was shown in; the server keeps it only when it names one Dravr speaks.
    let locale: String?

    enum CodingKeys: String, CodingKey {
        case termsVersion = "terms_version"
        case privacyVersion = "privacy_version"
        case age16Plus = "age_16_plus"
        case surface
        case locale
    }
}

/// The accept screen's state: whether the box is ticked, and the acceptance in flight or why it
/// failed. The blocking gate and the notice period's prompt share it.
///
/// Which versions to show is the session's to say (`AccountGate.legal`, or the user's
/// ``LegalStatus``), never this model's: after an acceptance or a stale refusal it reads the
/// session again, and the screen shows what that read said.
///
/// ```swift
/// @State private var acceptance = LegalAcceptanceModel(session: session, locale: "fr")
/// Toggle(isOn: $acceptance.isAgreed) { AcceptLabel(required) }
/// Button(...) { Task { await acceptance.accept(required) } }
///     .environment(\.isEnabled, acceptance.canAccept)
/// ```
@MainActor
@Observable
public final class LegalAcceptanceModel {
    /// What the last attempt left the screen saying.
    public enum Outcome: Equatable, Sendable {
        /// Nothing to say.
        case none
        /// The versions moved while the screen was open: the box was cleared, and the session
        /// read again shows the current ones.
        case versionsChanged
        /// The acceptance was not recorded; trying again may succeed.
        case failed(AccountError)
    }

    /// Whether the person ticked the box.
    public var isAgreed = false
    /// Whether an acceptance is in flight.
    public private(set) var isAccepting = false
    /// What the last attempt left the screen saying.
    public private(set) var outcome = Outcome.none

    private static let path = "/api/user/legal-acceptance"

    private let session: SessionManager
    private let locale: String?

    /// Creates the model.
    ///
    /// - Parameters:
    ///   - session: the signed-in session the acceptance is recorded for.
    ///   - locale: the language the screen is displayed in, as a language tag.
    public init(session: SessionManager, locale: String?) {
        self.session = session
        self.locale = locale
    }

    /// Whether the button may send: the box is ticked and nothing is in flight.
    public var canAccept: Bool {
        isAgreed && !isAccepting
    }

    /// Accepts the versions `required` names, as shown on the screen.
    ///
    /// On success the session records the server's answer and reads the session again, so the
    /// accept screen or prompt leaves. A refusal naming the versions as stale clears the box and
    /// reads the session again for the current ones; any other failure is kept for the screen to
    /// show with a retry.
    public func accept(_ required: LegalRequirement) async {
        guard canAccept else {
            return
        }
        isAccepting = true
        outcome = .none
        defer { isAccepting = false }
        let body = LegalAcceptanceBody(
            termsVersion: required.termsVersion, privacyVersion: required.privacyVersion, locale: locale)
        do throws(AccountError) {
            let status = try await Wire.read(
                LegalStatus.self, APIRequest(.post, Self.path, body: try Wire.body(body)),
                admission: .anyStanding, through: session)
            await session.adoptLegalStatus(status)
            await session.restore()
        } catch {
            await settle(error)
        }
    }

    /// Reads the session again, for a screen that does not know the requirement yet.
    public func reload() async {
        outcome = .none
        await session.restore()
    }

    private func settle(_ error: AccountError) async {
        guard !error.isCancellation else {
            return
        }
        if case .server(let refusal) = error.apiError, refusal.status == Self.badRequest,
            refusal.asksForLegalAcceptance
        {
            isAgreed = false
            outcome = .versionsChanged
            // The refusal names the current versions, so the screen shows them even when the
            // session read after it cannot reach the server.
            if let current = refusal.legalRequirement {
                await session.adoptLegalRequirement(current)
            }
            await session.restore()
        } else {
            outcome = .failed(error)
        }
    }

    private static let badRequest = 400
}
