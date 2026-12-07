// ABOUTME: How long a sign-in keeps looking again after a step that waits on the phone lost its answer.
// ABOUTME: Counts the window from the first loss and holds the pause before each look, which a return to the app ends.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A screen on which a sign-in waits for the person to answer on their phone.
enum PhoneWait {
    /// A number match, polled from the moment it shows.
    case numberMatch
    /// An approval, looked at again only once its held answer was lost.
    case approval

    /// Whether `phase` is this screen.
    func holds(_ phase: AccountSignInPhase) -> Bool {
        switch (self, phase) {
        case (.numberMatch, .numberMatch), (.approval, .approval): true
        default: false
        }
    }
}

/// The resume window of one sign-in and the pause before its next look.
///
/// A phone drops a held request when the person leaves the app to answer the provider's prompt,
/// while the server goes on with the step. ``AccountSignInModel`` keeps the screen and looks
/// again, for ``SignInServiceTerms/resumeWindow`` counted from the first loss; an answered step
/// starts the count over.
@MainActor
final class PhoneWaitResume {
    private let clock: any Clock<Duration>
    /// The time since the first loss, while one is looked for again.
    private var sinceFirstLoss: (@Sendable () -> Duration)?
    /// The pause before the next look, while one runs.
    private var pause: Task<Void, Never>?
    /// Whether the person came back while no pause ran: the next pause is skipped. A phone
    /// delivers the dropped request's failure after the app is in front again, so the return
    /// comes first.
    private var woken = false

    init(clock: any Clock<Duration>) {
        self.clock = clock
    }

    /// Whether a lost answer is being looked for again.
    var isLooking: Bool {
        sinceFirstLoss != nil
    }

    /// Records a lost answer, and says whether it is looked for again: within the window counted
    /// from the first loss.
    func lost() -> Bool {
        guard let sinceFirstLoss else {
            sinceFirstLoss = Self.stopwatch(clock)
            return true
        }
        return sinceFirstLoss() < SignInServiceTerms.resumeWindow
    }

    /// A step answered, or the sign-in ended: the next loss starts a new window, and a return
    /// during that step leaves the next pause as it is.
    func answered() {
        sinceFirstLoss = nil
        woken = false
    }

    /// Waits ``SignInServiceTerms/numberMatchRepoll`` before the next look, or less when
    /// ``wake()`` ends the pause first, or none when it came during the look before. Returns
    /// `false` when the calling task was cancelled.
    func waitBeforeLooking() async -> Bool {
        if woken {
            woken = false
            return !Task.isCancelled
        }
        let wait = Task { [clock] in
            _ = try? await clock.sleep(for: SignInServiceTerms.numberMatchRepoll)
        }
        pause = wait
        await withTaskCancellationHandler {
            await wait.value
        } onCancel: {
            wait.cancel()
        }
        if pause == wait {
            pause = nil
        }
        return !Task.isCancelled
    }

    /// Ends the pause running before the next look, so the look goes at once; with none
    /// running, the next pause is skipped. A request already on its way is left to answer.
    func wake() {
        if let pause {
            pause.cancel()
        } else {
            woken = true
        }
    }

    /// Measures the time from now on `clock`.
    private static func stopwatch<C: Clock<Duration>>(_ clock: C) -> @Sendable () -> Duration {
        let start = clock.now
        return { start.duration(to: clock.now) }
    }
}
