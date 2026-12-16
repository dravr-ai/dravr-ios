// ABOUTME: One account sign-in in its order: the credentials, then the provider's page in the web view, then the OAuth.
// ABOUTME: Runs each step against the server and decides the next; the sheet draws the phase and hosts the web view.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
public import Foundation
public import Observation

/// An account sign-in to one provider, from the sheet that opens on its credentials.
///
/// The order is the platform's, the same on every surface: the person's credentials, which the
/// server signs in with; when that fails, the provider's own page in the app's web view
/// (``ConnectPlan/offersProviderPage(tried:after:)``); then the card's authorization where it has
/// one (``ConnectPlan/oauthFallbackTarget(for:)``). A refusal that is not the person's
/// (``ConnectPlan/signInFallsBackToOAuth(reason:)``) moves on to the next step by itself; any
/// other failure shows itself with the ways on it has (``AccountSignInFailure``).
///
/// ```swift
/// switch signIn.phase {   // @State private var signIn: AccountSignInModel
/// case .credentials: CredentialsForm { await signIn.signIn($0) }
/// case .providerPage(let entry): WebView(page)   // page.load(entry.loginURL)
/// case .authorize(let target): finish(.authorize(target))
/// }
/// ```
///
/// The password and a code go to the server in one request each and are never kept or logged.
@MainActor
@Observable
public final class AccountSignInModel {
    /// The provider signed in to.
    public let target: AccountSignInTarget
    /// Where the sign-in starts, which ``begin()`` follows.
    public let start: AccountSignInStart
    /// Where the sign-in stands: the credentials, or for a start on the provider's page, finding it.
    public private(set) var phase: AccountSignInPhase
    /// Whether the person asked to leave a number match for another method, which is sent once
    /// the poll in flight answers.
    public private(set) var anotherMethodAsked = false
    /// Whether the provider's page opens again in the browser it was signed in with: only when the
    /// hand-over's answer was lost, so the same session is handed over. After any answer the page
    /// opens signed in nowhere, even one about the service and not the session: typing a password
    /// again beats handing over a refused session with no form to leave it by.
    public private(set) var keepsBrowser = false

    private let sources: DataSourcesModel
    private let consents: ConnectConsents
    private let authorization: AccountSignInTarget?
    private let makeAttemptID: @Sendable () -> String
    /// The attempt the steps of this sign-in name, while one is live.
    private var attemptID: String?
    /// Whether the provider's page was opened in this sign-in.
    private var providerPageTried = false
    /// The provider's page, once opened: its landing ends the sign-in there.
    private var entry: BrowserSignIn?
    /// The credential step in flight, which closing the sheet stops.
    private var running: Task<Void, Never>?
    /// Whether the sheet closed, so the refusal of a step its cancel stopped is not shown.
    private var closed = false
    /// The window in which a step that waits on the phone and lost its answer is looked for again.
    private let resume: PhoneWaitResume

    /// Creates a sign-in.
    ///
    /// - Parameters:
    ///   - sources: the data sources, whose catalogue, hand-over and cards the sign-in uses.
    ///   - target: the provider.
    ///   - card: the card being connected, which says whether an authorization follows a failure;
    ///     `nil` when the screen has none.
    ///   - consents: what the person agreed to before the sign-in.
    ///   - start: where the sign-in starts; ``begin()`` opens the provider's page for
    ///     ``AccountSignInStart/providerPage``, and the phase is ``AccountSignInPhase/signingIn``
    ///     until then, so the credentials form never shows.
    ///   - clock: what measures the wait between two looks at a step that waits on the phone, and
    ///     the window a lost answer is looked for in; `ContinuousClock()` in the app.
    ///   - makeAttemptID: names a sign-in attempt: 8 to 64 letters, digits or hyphens.
    public init(
        sources: DataSourcesModel,
        target: AccountSignInTarget,
        card: ProviderCard?,
        consents: ConnectConsents,
        start: AccountSignInStart = .credentials,
        clock: any Clock<Duration> = ContinuousClock(),
        makeAttemptID: @escaping @Sendable () -> String = { UUID().uuidString }
    ) {
        self.sources = sources
        self.target = target
        self.consents = consents
        self.start = start
        self.phase = start == .providerPage ? .signingIn : .credentials
        self.authorization = card.flatMap(ConnectPlan.oauthFallbackTarget(for:))
        self.resume = PhoneWaitResume(clock: clock)
        self.makeAttemptID = makeAttemptID
    }

    /// Starts the sign-in where ``start`` says, once: the provider's page opens for
    /// ``AccountSignInStart/providerPage``; the credentials wait for the person otherwise.
    public func begin() async {
        guard start == .providerPage, !providerPageTried else {
            return
        }
        await openProviderPage()
    }

    // MARK: - The credentials and their second factor

    /// Signs in with `credentials` and follows the server's answer.
    public func signIn(_ credentials: AccountCredentials) async {
        guard credentials.isComplete else {
            return
        }
        let attempt = makeAttemptID()
        attemptID = attempt
        phase = .signingIn
        await run { [self, sources, target, consents] in
            await perform(.credentials) { () async throws(AccountError) -> AccountSignInStep in
                try await sources.endpoints.signIn(
                    target: target, credentials: credentials, consents: consents, attemptID: attempt)
            }
        }
    }

    /// Answers the provider's second-factor choice with `option`. An approval on the phone is
    /// held by the server until the person answers; when its answer is lost on the way, the
    /// approval stays on screen and the sign-in looks again until it moves on.
    public func choose(_ option: TwoFactorOption) async {
        guard let attempt = attemptID else {
            return
        }
        let approval = option.id == SignInServiceTerms.Option.phoneApproval
        phase = approval ? .approval : .verifying
        await run { [self, sources] in
            await perform(.verification, waitsOnPhone: approval) { () async throws(AccountError) -> AccountSignInStep in
                try await sources.endpoints.selectTwoFactor(optionID: option.id, attemptID: attempt)
            }
            if approval, resume.isLooking {
                await followPhoneWait(.approval)
            }
        }
    }

    /// Sends the code the provider asked for.
    public func submit(code: String) async {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let attempt = attemptID, !code.isEmpty else {
            return
        }
        phase = .verifying
        await run { [self, sources] in
            await perform(.code) { () async throws(AccountError) -> AccountSignInStep in
                try await sources.endpoints.submitCode(code, attemptID: attempt)
            }
        }
    }

    /// Asks the server whether a number match moved on: at once, then every two seconds while the
    /// number shows, until the sign-in moves on or the calling task is cancelled. A poll holds the
    /// sign-in while it looks, so the other method ``useAnotherMethod()`` asks for is sent in a
    /// poll's place, never beside one. A poll whose answer was lost keeps the number on screen and
    /// is sent again, for ``SignInServiceTerms/resumeWindow`` from the first loss.
    public func followNumberMatch() async {
        await followPhoneWait(.numberMatch)
    }

    /// The person came back to the app, from the provider's prompt on their phone most often:
    /// on a number match or an approval, the pause before the next look ends, or is skipped when
    /// a look is on its way, so the sign-in looks again at once. A request on its way is left to
    /// answer.
    public func returnedToForeground() {
        if PhoneWait.numberMatch.holds(phase) || PhoneWait.approval.holds(phase) {
            resume.wake()
        }
    }

    /// Leaves a number match for the provider's other methods, once the poll in flight answers.
    public func useAnotherMethod() {
        if isMatchingNumber {
            anotherMethodAsked = true
        }
    }

    /// Whether a number match is on screen.
    private var isMatchingNumber: Bool {
        PhoneWait.numberMatch.holds(phase)
    }

    /// Looks at the step `wait` stands for until the sign-in leaves it or the calling task is
    /// cancelled: a number match at once, an approval after the pause, and each later look after
    /// the pause. The other method asked for during a poll that answered goes at once in the
    /// next poll's place; after a lost answer it waits the pause, since that step may still hold
    /// the sign-in.
    private func followPhoneWait(_ wait: PhoneWait) async {
        var pauseFirst = wait == .approval
        while wait.holds(phase), let attempt = attemptID {
            if pauseFirst, !anotherMethodAsked || resume.isLooking {
                guard await resume.waitBeforeLooking() else {
                    return
                }
            }
            pauseFirst = true
            guard wait.holds(phase) else {
                return
            }
            let option = anotherMethodAsked ? SignInServiceTerms.Option.anotherWay : SignInServiceTerms.Option.poll
            anotherMethodAsked = false
            await perform(.verification, waitsOnPhone: option == SignInServiceTerms.Option.poll) {
                [sources] () async throws(AccountError) -> AccountSignInStep in
                try await sources.endpoints.selectTwoFactor(optionID: option, attemptID: attempt)
            }
            // A poll that moved the sign-in off the number leaves nothing to ask for: a request
            // made during it must not leave the next number match the moment it shows.
            if !isMatchingNumber {
                anotherMethodAsked = false
            }
            guard !Task.isCancelled else {
                return
            }
        }
    }

    // MARK: - The provider's page

    /// Opens the provider's own sign-in page: the step after the credentials.
    public func openProviderPage() async {
        providerPageTried = true
        attemptID = nil
        phase = .signingIn
        if sources.browserSignIns.value == nil {
            await sources.loadBrowserSignIns()
        }
        guard let found = sources.browserSignIns.value?.first(where: { $0.provider == target.rawValue }),
            URL(string: found.loginURL) != nil
        else {
            fail(.providerPageFailed)
            return
        }
        entry = found
        phase = .providerPage(found)
    }

    /// Whether the web view's page at `url` is the provider's signed-in landing. When it is, the
    /// sign-in moves to the hand-over, so a second landing in the same redirect chain finds it on
    /// its way and is ignored.
    public func landed(at url: URL) -> Bool {
        guard let entry, entry.landed(at: url) else {
            return false
        }
        switch phase {
        case .providerPage, .takeover:
            phase = .handingOver
            return true
        default:
            return false
        }
    }

    /// Hands the server the provider's session among `cookies`, the web view's, and follows its
    /// answer. Only the cookies of the provider's domain are sent.
    public func handOver(_ cookies: [HTTPCookie]) async {
        guard let entry else {
            return
        }
        keepsBrowser = false
        let step: AccountSignInStep?
        do {
            step = try await sources.handOverBrowserSignIn(
                target: target, cookies: entry.sessionCookies(from: cookies), consents: consents)
        } catch {
            guard !Task.isCancelled, !error.isCancellation else {
                return
            }
            keepsBrowser = SignInServiceTerms.answerLost(error)
            let reason = error.apiError?.serverReason
            if ConnectPlan.signInFallsBackToOAuth(reason: reason) {
                await moveOn(.unavailable)
            } else {
                fail(reason == SignInServiceTerms.notRememberedReason ? .notRemembered : .providerPageFailed)
            }
            return
        }
        guard !Task.isCancelled else {
            return
        }
        switch step {
        case .connected:
            phase = .connected
        case .takeoverRequired(_, let address):
            followTakeover(address)
        case .failed:
            fail(.handOverRefused)
        case .twoFactorChoice, .codeRequired, .numberMatch, nil:
            fail(.providerPageFailed)
        }
    }

    // MARK: - The robot check

    /// Follows how the robot check ended, from the `message` its page posted at `origin`: the
    /// connect, the sign-in's next step, its refusal, or a failure that offers the next way in
    /// when it ended with no answer. A message posted by any other page than the check's own, or
    /// while no check is on screen, is not heard.
    public func takeoverEnded(_ message: String, from origin: URL) async {
        guard case .takeover(let page) = phase, TakeoverEnd.isPosted(from: origin, by: page),
            let end = TakeoverEnd(message: message)
        else {
            return
        }
        switch end {
        case .connected:
            await connected()
        case .answer(let step):
            await follow(step, from: .credentials)
        case .refusal(let error):
            await refused(error, during: .credentials)
        case .ended:
            // The server ended the attempt with the check: the next try is a new one.
            attemptID = nil
            fail(.takeoverEnded)
        }
    }

    // MARK: - After a failure

    /// The card's authorization, offered beside a failure: the sheet ends and the screen starts it.
    public func continueWithAuthorization() {
        if let authorization {
            phase = .authorize(authorization)
        }
    }

    /// Starts again where the sign-in started: the credentials, or the provider's page for a
    /// sign-in started there, which a link sent the person to so they would not type credentials
    /// the server's sign-in cannot use.
    public func retry() async {
        attemptID = nil
        anotherMethodAsked = false
        resume.answered()
        guard start == .providerPage else {
            phase = .credentials
            return
        }
        await openProviderPage()
    }

    /// Stops the sign-in as its sheet closes: the step in flight is abandoned and the server is
    /// asked to stop the attempt, whose request alone does not reach the sign-in service.
    public func close() async {
        closed = true
        running?.cancel()
        running = nil
        guard let attempt = attemptID, phase != .connected else {
            return
        }
        attemptID = nil
        // Best effort: the sheet is closing and nothing is left to tell whatever the answer.
        try? await sources.endpoints.cancelSignIn(attemptID: attempt)
    }

    // MARK: - Following the server

    /// Runs one credential step, and the looks that follow its lost answer, as a task that
    /// closing the sheet cancels.
    private func run(_ body: @escaping @MainActor @Sendable () async -> Void) async {
        let task = Task { await body() }
        running = task
        await task.value
        if running == task {
            running = nil
        }
    }

    /// Sends one step and follows its answer or its refusal. A step that `waitsOnPhone` and lost
    /// its answer within the resume window changes nothing: the screen stays, and the caller
    /// looks again.
    private func perform(
        _ step: AccountSignInFailure.Step,
        waitsOnPhone: Bool = false,
        _ send: @MainActor () async throws(AccountError) -> AccountSignInStep
    ) async {
        let answer: AccountSignInStep
        do {
            answer = try await send()
        } catch {
            guard !Task.isCancelled, !error.isCancellation else {
                return
            }
            if waitsOnPhone, SignInServiceTerms.answerLost(error), resume.lost() {
                return
            }
            resume.answered()
            await refused(error, during: step)
            return
        }
        resume.answered()
        guard !Task.isCancelled else {
            return
        }
        await follow(answer, from: step)
    }

    private func follow(_ answer: AccountSignInStep, from step: AccountSignInFailure.Step) async {
        switch answer {
        case .connected:
            await connected()
        case .twoFactorChoice(let options):
            phase = .twoFactorChoice(options)
        case .codeRequired(let rejected):
            phase = .code(rejected: rejected)
        case .numberMatch(let number):
            phase = .numberMatch(SignInServiceTerms.isMatchNumber(number) ? number : nil)
        case .failed(let reason):
            attemptID = nil
            switch step {
            case .credentials: fail(.turnedDown(reason: reason))
            case .verification: fail(.verificationRefused)
            case .code: fail(.codeRefused)
            }
        case .takeoverRequired(_, let address):
            followTakeover(address)
        }
    }

    private func refused(_ error: AccountError, during step: AccountSignInFailure.Step) async {
        let reason = error.apiError?.serverReason
        // This sheet's own cancel stopped the step: nothing is left to tell. A cancel from
        // anywhere else ends the sign-in, which says so.
        if reason == SignInServiceTerms.cancelledReason, closed {
            return
        }
        if error == .api(.transport(.timedOut)), let attempt = attemptID {
            // The request gave up waiting, but the sign-in service may still hold the attempt:
            // ask the server to stop it. Best effort: the failure below is shown whatever the answer.
            try? await sources.endpoints.cancelSignIn(attemptID: attempt)
        }
        attemptID = nil
        if ConnectPlan.signInFallsBackToOAuth(reason: reason) {
            await moveOn(reason == ConnectPlan.signInChallengeReason ? .challenged : .unavailable)
        } else if reason == SignInServiceTerms.expiredReason {
            fail(.expired)
        } else {
            fail(.refused(error, during: step))
        }
    }

    /// The next step of a sign-in that could not complete: the provider's page while it has not
    /// been tried, then the card's authorization, else the failure.
    private func moveOn(_ cause: AccountSignInFailure.Cause) async {
        if ConnectPlan.offersProviderPage(tried: providerPageTried, after: cause) {
            await openProviderPage()
        } else if let authorization {
            phase = .authorize(authorization)
        } else {
            fail(cause)
        }
    }

    private func connected() async {
        attemptID = nil
        await sources.load()
        phase = .connected
    }

    private func followTakeover(_ address: String) {
        guard let url = URL(string: address) else {
            fail(.takeoverEnded)
            return
        }
        phase = .takeover(url)
    }

    private func fail(_ cause: AccountSignInFailure.Cause) {
        phase = .failed(
            AccountSignInFailure(
                cause: cause,
                offersProviderPage: ConnectPlan.offersProviderPage(tried: providerPageTried, after: cause),
                authorization: authorization))
    }
}
