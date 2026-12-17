// ABOUTME: The account's own settings routes: display name, locale, theme, reply style, role, consent, time zone.
// ABOUTME: Wire shapes mirror dravr-platform `crates/pierre-auth/src/dto/auth.rs` and `routes/user_profile.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

private struct DisplayNameBody: Encodable {
    let displayName: String

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
    }
}

private struct LocaleBody: Encodable {
    let locale: String
}

/// `PUT /api/user/theme` reads JSON `null` as "follow the system", so the key is always written.
private struct ThemeBody: Encodable {
    let theme: ThemePin?

    enum CodingKeys: String, CodingKey {
        case theme
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(theme, forKey: .theme)
    }
}

private struct PersonaBody: Encodable {
    let persona: CoachingPersona
}

private struct CoachingRoleBody: Codable {
    let coachesOthers: Bool

    enum CodingKeys: String, CodingKey {
        case coachesOthers = "coaches_others"
    }
}

private struct TrainsBody: Encodable {
    let trains: Bool
}

/// The answer of `PUT /api/me/trains`: `nil` only when another write took the answer back.
private struct TrainsAnswer: Decodable {
    let trains: Bool?
}

private struct AnalyticsConsentBody: Encodable {
    let enabled: Bool
}

private struct TimeZoneBody: Codable {
    let timezone: String
}

/// The routes that read and change the signed-in person's own account settings.
///
/// None of them returns the session's user in a form the session can adopt: the profile route
/// answers a user with no tenant. ``ProfileModel`` therefore asks the session to check itself
/// with the server after a change, which is what republishes the user.
///
/// Changing the password is not here. `PUT /api/user/change-password` answers 401 for a wrong
/// current password, and a 401 is what ends a session in `SessionManager`.
public struct ProfileEndpoints: Sendable {
    private enum Path {
        static let onboardingStatus = "/api/me/onboarding-status"
        static let profile = "/api/user/profile"
        static let locale = "/api/user/locale"
        static let theme = "/api/user/theme"
        static let coachingPersona = "/api/user/coaching-persona"
        static let coachingRole = "/api/user/coaching-role"
        static let analyticsConsent = "/api/user/analytics-consent"
        static let timeZone = "/api/users/me/timezone"
        static let trains = "/api/me/trains"
    }

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Reads the onboarding answers and steps (`GET /api/me/onboarding-status`).
    ///
    /// - Throws: ``AccountError``.
    public func onboardingStatus() async throws(AccountError) -> OnboardingStatus {
        try await Wire.read(
            OnboardingStatus.self, APIRequest(.get, Path.onboardingStatus), admission: .activeOnly, through: session)
    }

    /// Sets the display name (`PUT /api/user/profile`). The server trims it and refuses an empty
    /// name or one over 100 characters with a 400.
    ///
    /// - Throws: ``AccountError``.
    public func setDisplayName(_ displayName: String) async throws(AccountError) {
        try await put(Path.profile, DisplayNameBody(displayName: displayName))
    }

    /// Sets the language the server writes to this person in (`PUT /api/user/locale`): one of
    /// `fr`, `en`, `es`, `de`, `pt`; anything else is a 400.
    ///
    /// - Throws: ``AccountError``.
    public func setLocale(_ locale: String) async throws(AccountError) {
        try await put(Path.locale, LocaleBody(locale: locale))
    }

    /// Pins a colour scheme across the person's devices, or clears the pin with `nil` so each
    /// device follows its system setting (`PUT /api/user/theme`).
    ///
    /// - Throws: ``AccountError``.
    public func setTheme(_ pin: ThemePin?) async throws(AccountError) {
        try await put(Path.theme, ThemeBody(theme: pin))
    }

    /// Sets the reply style of the coaching agent (`PUT /api/user/coaching-persona`).
    ///
    /// - Throws: ``AccountError``.
    public func setCoachingPersona(_ persona: CoachingPersona) async throws(AccountError) {
        try await put(Path.coachingPersona, PersonaBody(persona: persona))
    }

    /// Records whether the person coaches others (`PUT /api/user/coaching-role`) and returns the
    /// stored answer. A stated role: it grants no coach access.
    ///
    /// - Throws: ``AccountError``.
    public func setCoachesOthers(_ coachesOthers: Bool) async throws(AccountError) -> Bool {
        let request = APIRequest(
            .put, Path.coachingRole, body: try Wire.body(CoachingRoleBody(coachesOthers: coachesOthers)))
        return try await Wire.read(CoachingRoleBody.self, request, admission: .anyStanding, through: session)
            .coachesOthers
    }

    /// Records whether a coach trains too (`PUT /api/me/trains`) and returns the answer as the
    /// server then reads it. An account that coaches nobody is refused with a 403.
    ///
    /// - Throws: ``AccountError``.
    public func setTrains(_ trains: Bool) async throws(AccountError) -> Bool? {
        let request = APIRequest(.put, Path.trains, body: try Wire.body(TrainsBody(trains: trains)))
        return try await Wire.read(TrainsAnswer.self, request, admission: .activeOnly, through: session).trains
    }

    /// Gives or withdraws the consent to usage analytics (`PUT /api/user/analytics-consent`).
    ///
    /// - Throws: ``AccountError``.
    public func setAnalyticsConsent(_ enabled: Bool) async throws(AccountError) {
        try await put(Path.analyticsConsent, AnalyticsConsentBody(enabled: enabled))
    }

    /// Stores the device's IANA time zone, for example `America/Toronto`, and returns what the
    /// server stored (`PUT /api/users/me/timezone`). A name the server does not know is a 400.
    ///
    /// - Throws: ``AccountError``.
    public func setTimeZone(_ identifier: String) async throws(AccountError) -> String {
        let request = APIRequest(.put, Path.timeZone, body: try Wire.body(TimeZoneBody(timezone: identifier)))
        return try await Wire.read(TimeZoneBody.self, request, admission: .activeOnly, through: session).timezone
    }

    private func put(_ path: String, _ body: some Encodable) async throws(AccountError) {
        try await Wire.perform(
            APIRequest(.put, path, body: try Wire.body(body)), admission: .anyStanding, through: session)
    }
}
