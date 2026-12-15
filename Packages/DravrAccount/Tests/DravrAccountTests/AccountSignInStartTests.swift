// ABOUTME: Tests where an account sign-in starts: the credentials by default, the provider's own page for a connect link.
// ABOUTME: A sign-in started on the page never shows the credentials and sends none; a page it cannot find ends in a failure.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Account sign-in start")
@MainActor
struct AccountSignInStartTests {
    private static let login = "POST /api/providers/sciotte/login"
    private static let catalogue = "GET /api/providers/browser-signin"

    private func signIn(_ harness: AccountHarness, start: AccountSignInStart) -> AccountSignInModel {
        AccountSignInModel(
            sources: DataSourcesModel(session: harness.session), target: .garmin, card: nil,
            consents: ConnectConsents(), start: start, clock: ImmediateClock())
    }

    @Test("a sign-in started on the provider's page opens it without asking for the credentials")
    func providerPageFirst() async throws {
        let harness = try AccountHarness(routes: [Self.catalogue: try .capture(200, .browserSignIn)])
        let model = signIn(harness, start: .providerPage)
        #expect(model.phase == .signingIn)
        await model.begin()
        guard case .providerPage(let entry) = model.phase else {
            Issue.record("The sign-in did not open the provider's page: \(model.phase)")
            return
        }
        #expect(entry.provider == "garmin")
        #expect(!harness.server.requests.contains { $0.route == Self.login })
        await model.begin()
        #expect(harness.server.requests.filter { $0.route == Self.catalogue }.count == 1)
    }

    @Test("a sign-in started on the credentials waits for them")
    func credentialsFirst() async throws {
        let harness = try AccountHarness(routes: [:])
        let model = signIn(harness, start: .credentials)
        #expect(model.phase == .credentials)
        await model.begin()
        #expect(model.phase == .credentials)
        #expect(harness.server.requests.isEmpty)
    }

    @Test("a page start whose page cannot be found retries the page, never the credentials")
    func providerPageRetry() async throws {
        let harness = try AccountHarness(routes: [Self.catalogue: .status(503)])
        let model = signIn(harness, start: .providerPage)
        await model.begin()
        await model.retry()
        #expect(
            model.phase
                == .failed(
                    AccountSignInFailure(cause: .providerPageFailed, offersProviderPage: false, authorization: nil)))
        #expect(harness.server.requests.filter { $0.route == Self.catalogue }.count == 2)
        #expect(!harness.server.requests.contains { $0.route == Self.login })
    }

    @Test("a provider's page that cannot be found ends in a failure that offers no second try of it")
    func providerPageMissing() async throws {
        let harness = try AccountHarness(routes: [Self.catalogue: .status(503)])
        let model = signIn(harness, start: .providerPage)
        await model.begin()
        #expect(
            model.phase
                == .failed(
                    AccountSignInFailure(cause: .providerPageFailed, offersProviderPage: false, authorization: nil)))
    }
}
