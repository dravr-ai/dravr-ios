// ABOUTME: The observable account profile: the onboarding facts, and the writes that change the account.
// ABOUTME: A change that alters the session's user asks the session to check itself, which republishes it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What a profile or settings screen renders from and writes through.
///
/// The signed-in user itself is not kept here: `SessionModel.state` is its one source. This
/// model adds what the session does not carry (``onboarding``) and the writes. After a write
/// that changes the user (name, locale, reply style, analytics consent) the session is checked
/// with the server, so `SessionModel` publishes the updated user by itself.
///
/// ```swift
/// @State private var profile = ProfileModel(session: session)
/// ...
/// .task { await profile.load() }
/// Button(...) { Task { await profile.rename(to: draft) } }
/// ```
@MainActor
@Observable
public final class ProfileModel {
    /// The onboarding answers and steps.
    public private(set) var onboarding = Loadable<OnboardingStatus>()
    /// The write in flight, or why the last one failed.
    public private(set) var saving = SaveState()

    private let session: SessionManager
    private let endpoints: ProfileEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
        self.endpoints = ProfileEndpoints(session: session)
    }

    /// Loads the onboarding facts. Call it again to refresh; the value shown stays until the
    /// newer one arrives.
    public func load() async {
        let ticket = onboarding.begin()
        do {
            onboarding.succeed(try await endpoints.onboardingStatus(), for: ticket)
        } catch {
            onboarding.fail(error, for: ticket)
        }
    }

    /// Sets the display name. Returns whether the server stored it.
    @discardableResult
    public func rename(to displayName: String) async -> Bool {
        await save(republishingUser: true) { endpoints throws(AccountError) in
            try await endpoints.setDisplayName(displayName)
        }
    }

    /// Sets the language the server writes to this person in. Returns whether it was stored.
    @discardableResult
    public func setLocale(_ locale: String) async -> Bool {
        await save(republishingUser: true) { endpoints throws(AccountError) in
            try await endpoints.setLocale(locale)
        }
    }

    /// Pins a colour scheme across devices, or clears the pin with `nil`. Returns whether it was
    /// stored. The server never sends the pin back, so the caller keeps what it set.
    @discardableResult
    public func setTheme(_ pin: ThemePin?) async -> Bool {
        await save(republishingUser: false) { endpoints throws(AccountError) in
            try await endpoints.setTheme(pin)
        }
    }

    /// Sets the coaching agent's reply style. Returns whether it was stored.
    @discardableResult
    public func setCoachingPersona(_ persona: CoachingPersona) async -> Bool {
        await save(republishingUser: true) { endpoints throws(AccountError) in
            try await endpoints.setCoachingPersona(persona)
        }
    }

    /// Gives or withdraws the consent to usage analytics. Returns whether it was stored.
    @discardableResult
    public func setAnalyticsConsent(_ enabled: Bool) async -> Bool {
        await save(republishingUser: true) { endpoints throws(AccountError) in
            try await endpoints.setAnalyticsConsent(enabled)
        }
    }

    /// Records whether the person coaches others, then reloads ``onboarding``, which is where
    /// the server returns that answer. Returns whether it was stored.
    @discardableResult
    public func setCoachesOthers(_ coachesOthers: Bool) async -> Bool {
        let stored = await save(republishingUser: false) { endpoints throws(AccountError) in
            _ = try await endpoints.setCoachesOthers(coachesOthers)
        }
        if stored {
            await load()
        }
        return stored
    }

    /// Whether to show the person's own training. Until the server says they do not train, they do:
    /// nothing of theirs is taken away before the read answers, or when it fails.
    public var servesTraining: Bool {
        onboarding.value?.servesTraining ?? true
    }

    /// Records whether the person, a coach, trains too. The answer the write returns is in
    /// ``onboarding`` at once, so a read that then fails does not show the old one again; the read
    /// brings the steps the write changed. Returns whether it was stored.
    @discardableResult
    public func setTrains(_ trains: Bool) async -> Bool {
        var answer: Bool?
        let stored = await save(republishingUser: false) { endpoints throws(AccountError) in
            answer = try await endpoints.setTrains(trains)
        }
        if stored {
            onboarding.store { $0.trains = answer }
            await load()
        }
        return stored
    }

    /// Stores the device's IANA time zone, so the server dates this person's days as they live
    /// them. Returns whether it was stored.
    @discardableResult
    public func setTimeZone(_ identifier: String) async -> Bool {
        await save(republishingUser: false) { endpoints throws(AccountError) in
            _ = try await endpoints.setTimeZone(identifier)
        }
    }

    private func save(
        republishingUser: Bool,
        _ write: (ProfileEndpoints) async throws(AccountError) -> Void
    ) async -> Bool {
        guard saving.begin() else {
            return false
        }
        do {
            try await write(endpoints)
        } catch {
            saving.fail(error)
            return false
        }
        if republishingUser {
            await session.restore()
        }
        saving.succeed()
        return true
    }
}
