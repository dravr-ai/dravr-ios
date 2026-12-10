// ABOUTME: The device routes of APNs push: register this install's token, and stop pushing to it on sign-out.
// ABOUTME: Paths and bodies follow dravr-platform `crates/pierre-routes-groups/src/notifications.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import DravrFoundation
public import Foundation

/// This install's APNs device as the server stores it.
public struct PushDevice: Equatable, Sendable {
    /// The device token, lowercase hex.
    public let token: String
    /// The gateway the token was issued for.
    public let environment: APNsEnvironment
    /// Whether the person lets the app show alerts. The server keeps a device that does not and
    /// never pushes to it, nor counts it as reaching the person.
    public let alertsAllowed: Bool

    /// Creates the device from the token the system handed the app.
    public init(token: Data, environment: APNsEnvironment, alertsAllowed: Bool) {
        self.token = token.map { String(format: "%02x", $0) }.joined()
        self.environment = environment
        self.alertsAllowed = alertsAllowed
    }
}

/// `PUT` and `DELETE /api/notifications/devices/{installation_id}`.
///
/// The installation id is the app's `identifierForVendor`: stable across token rotation, so one
/// install holds one row per tenant and a `PUT` on every launch moves it to the current token. The
/// token travels in the body, never in the path, since paths are logged. Only the app's own
/// first-party sign-in may call either route.
public struct PushDeviceEndpoints: Sendable {
    /// What the server answers a registration with, beyond success.
    public enum Refusal {
        /// `403`: the caller is not Dravr's iOS app.
        public static let notTheApp = "not_the_app"
        /// `409`: the session names no sign-in to bind the device to; refresh it, then register again.
        public static let refreshSession = "refresh_session"
        /// `422`: the environment, the bundle id, the token or the installation id is not one the
        /// server stores.
        public static let invalidDevice = "invalid_device"
    }

    private static let prefix = "/api/notifications/devices/"
    /// The longest an unregister waits: it runs on the way to signing out, which waits for it.
    static let unregisterTimeout = Duration.seconds(10)

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Registers `device` as the install `installationID` of the app `bundleID`. `204` on success.
    ///
    /// - Throws: ``AccountError``: `403` ``Refusal/notTheApp``, `409` ``Refusal/refreshSession``,
    ///   `422` ``Refusal/invalidDevice``, or ``AccountError/notSent(_:)`` for an account that is
    ///   not active (the route answers such an account `401`).
    public func register(
        _ device: PushDevice, installationID: String, bundleID: String
    ) async throws(AccountError) {
        let body = try Wire.body(
            RegisterDeviceBody(
                token: device.token, environment: device.environment.rawValue, bundleID: bundleID,
                alertsAllowed: device.alertsAllowed))
        try await Wire.perform(
            APIRequest(.put, try Route.path(Self.prefix, installationID), body: body), admission: .activeOnly,
            through: session)
    }

    /// Stops the pushes to the install `installationID`. `204` whether or not it was registered.
    ///
    /// - Throws: ``AccountError``.
    public func unregister(installationID: String) async throws(AccountError) {
        try await Wire.perform(
            APIRequest(.delete, try Route.path(Self.prefix, installationID), timeout: Self.unregisterTimeout),
            admission: .activeOnly, through: session)
    }
}

/// The body of `PUT /api/notifications/devices/{installation_id}`.
private struct RegisterDeviceBody: Encodable, Sendable {
    let token: String
    let environment: String
    let bundleID: String
    let alertsAllowed: Bool

    enum CodingKeys: String, CodingKey {
        case token
        case environment
        case bundleID = "bundle_id"
        case alertsAllowed = "alerts_allowed"
    }
}
