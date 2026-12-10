// ABOUTME: Keeps the server's record of this install's APNs device current: put on launch, token and sign-in.
// ABOUTME: Deleted before sign-out. An actor over the device routes; the app hands it the system's token.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import DravrFoundation
public import Foundation
import OSLog

extension LogCategory {
    /// The APNs device registration.
    static let push = LogCategory(rawValue: "push")
}

/// What this install tells the server about its device.
///
/// The system issues a token whether or not the person allows alerts, so the app registers for
/// remote notifications on every launch, sign-in and return to the foreground, and puts what it
/// gets with whether alerts are allowed now. The server's row is keyed by the installation id, so
/// putting it again is harmless and moves the row to a new token or a new account; nothing is kept
/// on the device beyond the token in memory.
///
/// ```swift
/// let registration = PushRegistration(
///     session: manager, environment: .sandbox, bundleID: "ai.dravr.app",
///     installationID: { await UIDevice.current.identifierForVendor?.uuidString },
///     alertsAllowed: { await center.alertsAllowed() })
/// await registration.expectToken()                   // before asking the system for a token
/// await registration.receive(token: deviceToken)     // the app delegate's callback
/// await registration.unregister()                    // before the session signs out
/// ```
///
/// A refusal the server documents is final for that try (`403` the caller is not the app, `422`
/// the device is described wrongly) and is logged; `409 refresh_session` refreshes the session and
/// puts once more. A network failure is left for the next launch or foreground to put again.
public actor PushRegistration {
    /// How one registration or unregistration ended.
    public enum Outcome: Equatable, Sendable {
        /// The server holds the device as it stands now.
        case registered
        /// The server stopped pushing to this install.
        case unregistered
        /// No token has been issued yet; the system's callback brings one.
        case noToken
        /// The system gave no installation id (`identifierForVendor` is `nil` until the device
        /// is unlocked after a restart); the next foreground tries again.
        case noInstallation
        /// Nobody is signed in, or the account is not active, so nothing was sent.
        case notSent
        /// The server refused the device with `status` and `details.reason`, and would again.
        case refused(status: Int, reason: String?)
        /// The request failed on the way (offline, a 5xx); the next launch or foreground puts again.
        case failed(APIError)
    }

    private let endpoints: PushDeviceEndpoints
    private let session: SessionManager
    private let environment: APNsEnvironment
    private let bundleID: String
    private let installationID: @Sendable () async -> String?
    private let alertsAllowed: @Sendable () async -> Bool
    private var token: Data?
    /// Moved on by every ``unregister()``: a registration that began before it puts nothing.
    private var generation = 0
    /// Whether a token the system issues is for a signed-in account: cleared by ``unregister()``,
    /// so a token asked for before a sign-out and issued after it puts nothing, and set again by
    /// ``expectToken()`` when the app next asks the system for one.
    private var awaitsToken = true

    /// Creates the registration over the signed-in session.
    ///
    /// - Parameters:
    ///   - session: the session whose account the device is registered for.
    ///   - environment: the gateway this build's tokens are issued for.
    ///   - bundleID: the app's bundle id, which the server checks against its push topic.
    ///   - installationID: this install's `identifierForVendor`, read when a request is made.
    ///   - alertsAllowed: whether the person lets the app show alerts, read when a request is made.
    public init(
        session: SessionManager, environment: APNsEnvironment, bundleID: String,
        installationID: @escaping @Sendable () async -> String?, alertsAllowed: @escaping @Sendable () async -> Bool
    ) {
        self.session = session
        self.endpoints = PushDeviceEndpoints(session: session)
        self.environment = environment
        self.bundleID = bundleID
        self.installationID = installationID
        self.alertsAllowed = alertsAllowed
    }

    /// Says the app is asking the system for a token for the signed-in account. Call it before
    /// each request, so the token that answers it is registered even after an earlier sign-out.
    public func expectToken() {
        awaitsToken = true
    }

    /// Keeps the token the system just issued and registers it, unless a sign-out came after the
    /// app asked for it (``expectToken()``).
    @discardableResult
    public func receive(token: Data) async -> Outcome {
        guard awaitsToken else {
            return logged(.notSent)
        }
        self.token = token
        return await register()
    }

    /// Registers the last token issued, as it stands now: the account signed in and whether
    /// alerts are allowed.
    @discardableResult
    public func register() async -> Outcome {
        guard let token else {
            return .noToken
        }
        let started = generation
        guard let installation = await installationID() else {
            return .noInstallation
        }
        let device = PushDevice(token: token, environment: environment, alertsAllowed: await alertsAllowed())
        // The actor runs other calls while this one waits: a sign-out's delete may have begun.
        guard generation == started else {
            return logged(.notSent)
        }
        let first = await put(device, installation)
        guard case .refused(_, PushDeviceEndpoints.Refusal.refreshSession) = first else {
            return logged(first)
        }
        // The session predates the server naming its sign-in: a refresh names it.
        do {
            try await session.renew()
        } catch {
            return logged(error == .signedOut ? .notSent : .failed(error))
        }
        guard generation == started else {
            return logged(.notSent)
        }
        return logged(await put(device, installation))
    }

    /// Tells the server to stop pushing to this install. Call it before signing out, while the
    /// session still holds its token; the sign-out goes on whatever this answers.
    ///
    /// The token is dropped first and the registrations under way are told to stop, so a
    /// ``register()`` that began before the delete, or runs while it is on its way (a return to
    /// the foreground), puts nothing back for the account that is leaving; the next sign-in asks
    /// the system for the token again. A PUT already on the wire can still land after the delete:
    /// the server binds the device to the sign-in, which the sign-out revokes, and never pushes to
    /// a device whose sign-in is no longer live.
    ///
    /// The sign-out waits for this call, which the request's own timeout bounds.
    @discardableResult
    public func unregister() async -> Outcome {
        token = nil
        awaitsToken = false
        generation += 1
        guard let installation = await installationID() else {
            return .noInstallation
        }
        do {
            try await endpoints.unregister(installationID: installation)
            return logged(.unregistered)
        } catch {
            return logged(Self.outcome(of: error))
        }
    }

    private func put(_ device: PushDevice, _ installation: String) async -> Outcome {
        do {
            try await endpoints.register(device, installationID: installation, bundleID: bundleID)
            return .registered
        } catch {
            return Self.outcome(of: error)
        }
    }

    private static func outcome(of error: AccountError) -> Outcome {
        switch error {
        case .notSent:
            return .notSent
        case .api(.signedOut):
            return .notSent
        case .api(let failure):
            if case .server(let refusal) = failure, Self.finalStatuses.contains(refusal.status) {
                return .refused(status: refusal.status, reason: refusal.reason)
            }
            return .failed(failure)
        }
    }

    /// The refusals a second try would meet again: the caller, the device's description, the
    /// session's binding.
    private static let finalStatuses: Set<Int> = [403, 409, 422]

    /// Logs `outcome` (never the token) and returns it.
    private func logged(_ outcome: Outcome) -> Outcome {
        let logger = Log.logger(.push)
        switch outcome {
        case .registered:
            logger.info("APNs device registered (\(self.environment.rawValue, privacy: .public))")
        case .unregistered:
            logger.info("APNs device unregistered")
        case .noToken, .noInstallation, .notSent:
            logger.info("APNs device not sent: \(String(describing: outcome), privacy: .public)")
        case .refused(let status, let reason):
            logger.error(
                "APNs device refused: HTTP \(status, privacy: .public) \(reason ?? "no reason", privacy: .public)")
        case .failed(let error):
            logger.notice("APNs device not reached: \(error.logLabel, privacy: .public)")
        }
        return outcome
    }
}
